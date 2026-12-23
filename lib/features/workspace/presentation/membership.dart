import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/error/app_exception.dart';
import '../../../core/theme/sobrano_controls.dart';
import '../../../shared/providers/providers.dart';
import '../../auth/presentation/auth_notifier.dart';
import '../data/workspace_api.dart';

final membershipsProvider = FutureProvider.autoDispose<List<Membership>>((ref) {
  ref.watch(sessionNotifierProvider);
  ref.watch(authNotifierProvider);
  return ref.watch(workspaceApiProvider).memberships();
});

class MembershipPanel extends ConsumerStatefulWidget {
  const MembershipPanel({super.key, this.workspace});
  final String? workspace;
  @override
  ConsumerState<MembershipPanel> createState() => _MembershipPanelState();
}

class _MembershipPanelState extends ConsumerState<MembershipPanel> {
  bool busy = false;
  String? feedback;

  Future<void> change(String action, {Membership? item, String? email}) async {
    if (busy) return;
    final id = widget.workspace ?? item!.workspace;
    setState(() {
      busy = true;
      feedback = null;
    });
    try {
      await ref
          .read(workspaceApiProvider)
          .changeMembership(id, action, email: email, invitation: item?.id);
      if (!mounted) return;
      ref.invalidate(membershipsProvider);
      if (action == 'invite')
        feedback =
            'Eligible accounts receive an invitation in Workspaces. It expires in seven days.';
      if (action == 'cancel')
        feedback = 'Any pending invitation for that address was withdrawn.';
    } on AppException catch (e) {
      feedback = e.message;
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> invite() async {
    String address = '';
    final action = await showSobranoDialog<String>(
      context,
      (dialog) => SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              'Invite by email',
              style: Theme.of(dialog).textTheme.titleLarge,
            ),
            const SizedBox(height: 12),
            TextField(
              keyboardType: TextInputType.emailAddress,
              autocorrect: false,
              decoration: const InputDecoration(labelText: 'Email'),
              onChanged: (v) => address = v.trim(),
            ),
            const SizedBox(height: 12),
            Wrap(
              children: [
                TextButton(
                  onPressed: () => Navigator.pop(dialog, 'cancel'),
                  child: const Text('Withdraw invitation'),
                ),
                FilledButton(
                  onPressed: () => Navigator.pop(dialog, 'invite'),
                  child: const Text('Invite'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
    if (!mounted || action == null) return;
    if (!RegExp(r'^[^\s@]+@[^\s@]+$').hasMatch(address)) {
      setState(() => feedback = 'Enter a valid email address.');
      return;
    }
    await change(action, email: address);
  }

  Future<void> confirm(Membership item, String action) async {
    final label = action == 'remove' ? 'Remove member' : 'Leave workspace';
    final yes = await showSobranoDialog<bool>(
      context,
      (dialog) => SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('$label?', style: Theme.of(context).textTheme.titleMedium),
            Text(action == 'remove' ? item.label : item.name),
            Wrap(
              children: [
                TextButton(
                  onPressed: () => Navigator.pop(dialog),
                  child: const Text('Cancel'),
                ),
                TextButton(
                  onPressed: () => Navigator.pop(dialog, true),
                  child: Text(label),
                ),
              ],
            ),
          ],
        ),
      ),
    );
    if (mounted && yes == true) await change(action, item: item);
  }

  @override
  Widget build(BuildContext context) {
    final data = ref.watch(membershipsProvider);
    final owned = widget.workspace != null;
    final items =
        data.asData?.value.where(
          (item) => owned
              ? item.role == 'member' && item.workspace == widget.workspace
              : item.role != 'member',
        ) ??
        const <Membership>[];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (owned)
          TextButton.icon(
            onPressed: busy ? null : invite,
            icon: const Icon(Icons.add_circle_outline),
            label: const Text('Invite member'),
          ),
        if (busy) const LinearProgressIndicator(),
        if (data.hasError)
          TextButton(
            onPressed: () => ref.invalidate(membershipsProvider),
            child: const Text('Retry invitations'),
          ),
        if (feedback != null) Text(feedback!),
        for (final item in items)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      ContactFaces([
                        item.label.isEmpty
                            ? '?'
                            : item.label.characters.first.toUpperCase(),
                      ], active: true),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          owned ? item.label : item.name,
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                      ),
                    ],
                  ),
                  if (!owned)
                    Text(
                      item.role == 'pending'
                          ? 'Invited by ${item.label}'
                          : 'Owner · ${item.label}',
                    ),
                  if (item.role == 'pending')
                    Wrap(
                      children: [
                        TextButton(
                          onPressed: busy
                              ? null
                              : () => change('decline', item: item),
                          child: const Text('Decline'),
                        ),
                        FilledButton(
                          onPressed: busy
                              ? null
                              : () => change('accept', item: item),
                          child: const Text('Accept'),
                        ),
                      ],
                    )
                  else
                    TextButton(
                      onPressed: busy
                          ? null
                          : () => confirm(item, owned ? 'remove' : 'leave'),
                      child: Text(owned ? 'Remove member' : 'Leave workspace'),
                    ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}
