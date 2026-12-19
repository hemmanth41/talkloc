import 'package:flutter/material.dart';

import 'backend.dart';
import 'theme.dart';

class Friend {
  Friend(this.uid, this.name, this.username);

  final String uid;
  final String name;
  final String username;
}

/// Name a circle and pick the people in it (from people you are connected with).
class NewCircleScreen extends StatefulWidget {
  const NewCircleScreen({super.key, required this.friends});

  final List<Friend> friends;

  @override
  State<NewCircleScreen> createState() => _NewCircleScreenState();
}

class _NewCircleScreenState extends State<NewCircleScreen> {
  final TextEditingController _name = TextEditingController();
  final Set<String> _picked = <String>{};
  bool _busy = false;
  String? _problem;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _create() async {
    final name = _name.text.trim();
    if (name.isEmpty) {
      setState(() => _problem = 'Give the circle a name.');
      return;
    }
    if (_picked.isEmpty) {
      setState(() => _problem = 'Pick at least one person.');
      return;
    }
    setState(() {
      _busy = true;
      _problem = null;
    });
    final err = await Backend.createCircle(name, _picked.toList());
    if (!mounted) return;
    if (err == null) {
      Navigator.of(context).pop(true);
    } else {
      setState(() {
        _busy = false;
        _problem = err;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        backgroundColor: AppColors.cream,
        title: const Text('New circle',
            style: TextStyle(fontWeight: FontWeight.w700)),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
        children: [
          TextField(
            controller: _name,
            maxLength: 30,
            textCapitalization: TextCapitalization.words,
            decoration: const InputDecoration(
              labelText: 'Circle name',
              hintText: 'Family Trip',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 8),
          const Text(
            'Only the people you pick can talk to the circle and see each '
            'other\'s location. Up to 7 people.',
            style: TextStyle(color: AppColors.muted, height: 1.4),
          ),
          const SizedBox(height: 16),
          if (widget.friends.isEmpty)
            const Text(
              'You have no connected people yet. Add a person first and wait '
              'until they accept.',
              style: TextStyle(color: AppColors.muted),
            ),
          for (final f in widget.friends)
            CheckboxListTile(
              value: _picked.contains(f.uid),
              onChanged: (v) {
                setState(() {
                  if (v == true) {
                    if (_picked.length < 7) _picked.add(f.uid);
                  } else {
                    _picked.remove(f.uid);
                  }
                });
              },
              activeColor: AppColors.green,
              contentPadding: EdgeInsets.zero,
              controlAffinity: ListTileControlAffinity.trailing,
              secondary: CircleAvatar(
                backgroundColor: AppColors.green,
                child: Text(
                  f.name.isEmpty ? '?' : f.name.substring(0, 1).toUpperCase(),
                  style: const TextStyle(color: Colors.white),
                ),
              ),
              title: Text(f.name,
                  style: const TextStyle(fontWeight: FontWeight.w600)),
              subtitle: f.username.isEmpty ? null : Text('@${f.username}'),
            ),
          if (_problem != null) ...[
            const SizedBox(height: 8),
            Text(_problem!, style: const TextStyle(color: AppColors.orangeDark)),
          ],
          const SizedBox(height: 16),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: AppColors.orange,
              minimumSize: const Size.fromHeight(52),
            ),
            onPressed: _busy ? null : _create,
            child: Text(_busy ? 'Creating...' : 'Create circle'),
          ),
        ],
      ),
    );
  }
}
