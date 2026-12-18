import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

import 'backend.dart';
import 'setup_screen.dart';
import 'push.dart';
import 'talk_screen.dart';
import 'theme.dart';

/// Your people: accepted connections to talk with, and waiting requests.
class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key, required this.profile});

  final Map<String, dynamic> profile;

  Future<void> _addPerson(BuildContext context) async {
    final controller = TextEditingController();
    String? problem;
    var busy = false;
    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setState) => AlertDialog(
          title: const Text('Add a person'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Type their PinTalk username. They get a request and must '
                'accept before you can talk.',
                style: TextStyle(height: 1.4),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: controller,
                autofocus: true,
                autocorrect: false,
                decoration: const InputDecoration(
                  labelText: 'Username',
                  prefixText: '@',
                ),
              ),
              if (problem != null) ...[
                const SizedBox(height: 10),
                Text(problem!, style: const TextStyle(color: AppColors.orangeDark)),
              ],
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('Cancel'),
            ),
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: AppColors.orange),
              onPressed: busy
                  ? null
                  : () async {
                      setState(() {
                        busy = true;
                        problem = null;
                      });
                      final result = await Backend.sendRequest(controller.text);
                      if (result == null) {
                        if (ctx.mounted) Navigator.of(ctx).pop();
                      } else {
                        setState(() {
                          busy = false;
                          problem = result;
                        });
                      }
                    },
              child: const Text('Send request'),
            ),
          ],
        ),
      ),
    );
    controller.dispose();
  }

  void _talk(BuildContext context, String id, String name) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => TalkScreen(
          partnerLabel: name,
          connectionId: id,
          ringOnStart: true,
          tokenProvider: () => Backend.roomAccess(id),
        ),
      ),
    );
  }

  Future<void> _nudge(BuildContext context, String id, String name) async {
    final messenger = ScaffoldMessenger.of(context);
    final result = await Backend.ring(id, 'nudge');
    final sent = result['sent'];
    final reason = '${result['reason']}';
    messenger.showSnackBar(
      SnackBar(
        content: Text(
          sent is int && sent > 0
              ? 'Nudge sent to $name.'
              : reason == 'throttled'
                  ? 'You nudged $name a moment ago. Try again soon.'
                  : '$name has not opened PinTalk on a phone yet.',
        ),
      ),
    );
  }

  Future<void> _confirmRemove(
    BuildContext context,
    String id,
    String title,
    String action,
  ) async {
    final yes = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppColors.orange),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text(action),
          ),
        ],
      ),
    );
    if (yes == true) await Backend.remove(id);
  }

  @override
  Widget build(BuildContext context) {
    final me = Backend.uid;
    return Scaffold(
      appBar: AppBar(
        backgroundColor: AppColors.cream,
        title: const Text('PinTalk', style: TextStyle(fontWeight: FontWeight.w700)),
        actions: [
          PopupMenuButton<String>(
            onSelected: (v) {
              if (v == 'out') Backend.signOut();
              if (v == 'manual') {
                Navigator.of(context).push(
                  MaterialPageRoute<void>(builder: (_) => const SetupScreen()),
                );
              }
            },
            itemBuilder: (_) => const [
              PopupMenuItem(value: 'manual', child: Text('Manual test mode')),
              PopupMenuItem(value: 'out', child: Text('Sign out')),
            ],
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: AppColors.orange,
        foregroundColor: Colors.white,
        onPressed: () => _addPerson(context),
        icon: const Icon(Icons.person_add_alt_1),
        label: const Text('Add person'),
      ),
      body: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
        stream: Backend.myConnections(),
        builder: (context, snap) {
          if (snap.hasError) {
            return Center(child: Text('Could not load: ${snap.error}'));
          }
          if (!snap.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          final incoming = <_Row>[];
          final outgoing = <_Row>[];
          final friends = <_Row>[];
          for (final doc in snap.data!.docs) {
            final d = doc.data();
            final members = List<String>.from(d['members'] as List);
            final other = members.firstWhere((m) => m != me, orElse: () => '');
            final names = Map<String, dynamic>.from(d['names'] as Map? ?? {});
            final users = Map<String, dynamic>.from(d['usernames'] as Map? ?? {});
            final row = _Row(
              doc.id,
              (names[other] as String?) ?? 'Friend',
              (users[other] as String?) ?? '',
            );
            if (d['status'] == 'accepted') {
              friends.add(row);
            } else if (d['requestedBy'] == me) {
              outgoing.add(row);
            } else {
              incoming.add(row);
            }
          }

          if (incoming.isEmpty && outgoing.isEmpty && friends.isEmpty) {
            return Padding(
              padding: const EdgeInsets.all(32),
              child: Center(
                child: Text(
                  'No one yet.\n\nTap "Add person" and type a friend\'s '
                  'username.\n\nYour username is @${profile['username']}',
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 16,
                    height: 1.4,
                    color: AppColors.muted,
                  ),
                ),
              ),
            );
          }

          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 100),
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(4, 0, 4, 12),
                child: Text(
                  'You are ${profile['displayName']} (@${profile['username']})',
                  style: const TextStyle(color: AppColors.muted),
                ),
              ),
              if (incoming.isNotEmpty) _heading('Requests for you'),
              for (final r in incoming)
                _card(
                  r,
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      TextButton(
                        onPressed: () => Backend.remove(r.id),
                        child: const Text('Decline'),
                      ),
                      FilledButton(
                        style: FilledButton.styleFrom(
                          backgroundColor: AppColors.green,
                        ),
                        onPressed: () => Backend.accept(r.id),
                        child: const Text('Accept'),
                      ),
                    ],
                  ),
                ),
              if (friends.isNotEmpty) _heading('Your people'),
              for (final r in friends)
                _card(
                  r,
                  onTap: () => _talk(context, r.id, r.name),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        tooltip: 'Send a quiet nudge',
                        onPressed: () => _nudge(context, r.id, r.name),
                        icon: const Icon(
                          Icons.notifications_active_outlined,
                          color: AppColors.green,
                        ),
                      ),
                      IconButton(
                        tooltip: 'Remove',
                        onPressed: () => _confirmRemove(
                          context,
                          r.id,
                          'Remove ${r.name}?',
                          'Remove',
                        ),
                        icon: const Icon(Icons.close, color: AppColors.muted),
                      ),
                      FilledButton.icon(
                        style: FilledButton.styleFrom(
                          backgroundColor: AppColors.orange,
                        ),
                        onPressed: () => _talk(context, r.id, r.name),
                        icon: const Icon(Icons.mic, size: 18),
                        label: const Text('Talk'),
                      ),
                    ],
                  ),
                ),
              if (outgoing.isNotEmpty) _heading('Waiting for them to accept'),
              for (final r in outgoing)
                _card(
                  r,
                  trailing: TextButton(
                    onPressed: () => _confirmRemove(
                      context,
                      r.id,
                      'Cancel the request to ${r.name}?',
                      'Cancel request',
                    ),
                    child: const Text('Cancel'),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }

  Widget _heading(String text) => Padding(
        padding: const EdgeInsets.fromLTRB(4, 14, 4, 8),
        child: Text(
          text,
          style: const TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w700,
            color: AppColors.muted,
          ),
        ),
      );

  Widget _card(_Row r, {Widget? trailing, VoidCallback? onTap}) => Card(
        elevation: 0,
        color: AppColors.sand,
        margin: const EdgeInsets.only(bottom: 8),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        child: ListTile(
          onTap: onTap,
          leading: CircleAvatar(
            backgroundColor: AppColors.green,
            child: Text(
              r.name.isEmpty ? '?' : r.name.substring(0, 1).toUpperCase(),
              style: const TextStyle(color: Colors.white),
            ),
          ),
          title: Text(r.name, style: const TextStyle(fontWeight: FontWeight.w600)),
          subtitle: r.username.isEmpty ? null : Text('@${r.username}'),
          trailing: trailing,
        ),
      );
}

class _Row {
  _Row(this.id, this.name, this.username);

  final String id;
  final String name;
  final String username;
}
