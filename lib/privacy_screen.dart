import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

import 'backend.dart';
import 'privacy.dart';
import 'theme.dart';

/// "Location sharing": who can see you, accuracy, auto-stop and pause.
class PrivacyScreen extends StatefulWidget {
  const PrivacyScreen({super.key});

  @override
  State<PrivacyScreen> createState() => _PrivacyScreenState();
}

class _PrivacyScreenState extends State<PrivacyScreen> {
  static const _line = Color(0xFFECE9E1);

  Widget _switch(bool value, ValueChanged<bool>? onChanged, {Color? track}) {
    return Switch(
      value: value,
      onChanged: onChanged,
      activeThumbColor: Colors.white,
      activeTrackColor: track ?? AppColors.green,
      inactiveThumbColor: Colors.white,
      inactiveTrackColor: const Color(0xFF8C887D),
      trackOutlineColor: const WidgetStatePropertyAll(Colors.transparent),
    );
  }

  Widget _row({
    required Widget leading,
    required String title,
    required String subtitle,
    required Widget trailing,
    bool last = false,
  }) {
    return Container(
      constraints: const BoxConstraints(minHeight: 56),
      padding: const EdgeInsets.fromLTRB(14, 6, 6, 6),
      decoration: BoxDecoration(
        border: last ? null : const Border(bottom: BorderSide(color: _line)),
      ),
      child: Row(
        children: [
          leading,
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
                ),
                Text(
                  subtitle,
                  style: const TextStyle(fontSize: 12, color: AppColors.muted),
                ),
              ],
            ),
          ),
          trailing,
        ],
      ),
    );
  }

  Widget _initialsBox(String name) => Container(
        width: 36,
        height: 36,
        alignment: Alignment.center,
        decoration: const BoxDecoration(color: AppColors.green, shape: BoxShape.circle),
        child: Text(
          name.isEmpty ? '?' : name.substring(0, 1).toUpperCase(),
          style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700),
        ),
      );

  Widget _groupBox(Color c) => Container(
        width: 36,
        height: 36,
        decoration: BoxDecoration(color: c, borderRadius: BorderRadius.circular(12)),
        child: const Icon(Icons.groups_2_outlined, color: Colors.white, size: 20),
      );

  @override
  Widget build(BuildContext context) {
    final me = Backend.uid;
    return Scaffold(
      backgroundColor: AppColors.cream,
      appBar: AppBar(
        backgroundColor: AppColors.cream,
        title: const Text('Location sharing',
            style: TextStyle(fontWeight: FontWeight.w700, fontSize: 22)),
      ),
      body: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
        stream: Backend.myConnections(),
        builder: (context, connSnap) {
          return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
            stream: Backend.myCircles(),
            builder: (context, circSnap) {
              final rooms = <_Room>[];
              for (final d in connSnap.data?.docs ?? const []) {
                final data = d.data();
                if (data['status'] != 'accepted') continue;
                final members = List<String>.from(data['members'] as List);
                final other = members.firstWhere((m) => m != me, orElse: () => '');
                final names = Map<String, dynamic>.from(data['names'] as Map? ?? {});
                rooms.add(_Room(d.id, (names[other] as String?) ?? 'Friend',
                    'Private chat', false));
              }
              var groupCount = 0;
              for (final d in circSnap.data?.docs ?? const []) {
                final data = d.data();
                final n = (data['members'] as List).length;
                groupCount++;
                rooms.add(_Room(Backend.circleRoomId(d.id),
                    (data['name'] as String?) ?? 'Circle', 'Group \u00b7 $n members', true));
              }
              final paused = Privacy.paused;
              final live = Privacy.master && !paused;

              return ListView(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
                children: [
                  Container(
                    constraints: const BoxConstraints(minHeight: 84),
                    padding: const EdgeInsets.fromLTRB(18, 8, 8, 8),
                    decoration: BoxDecoration(
                      color: live ? AppColors.green : const Color(0xFF5B6664),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                paused
                                    ? 'Sharing paused'
                                    : (Privacy.master
                                        ? 'Sharing live location'
                                        : 'Sharing is off'),
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontWeight: FontWeight.w700,
                                  fontSize: 17,
                                ),
                              ),
                              Text(
                                live
                                    ? 'Visible only to the ${rooms.where((r) => Privacy.roomOn(r.id)).length} chats and circles you chose'
                                    : 'No one can see your location',
                                style: const TextStyle(
                                    color: Color(0xE0FFFFFF), fontSize: 13),
                              ),
                            ],
                          ),
                        ),
                        Switch(
                          value: Privacy.master,
                          onChanged: (v) async {
                            await Privacy.setMaster(v);
                            if (mounted) setState(() {});
                          },
                          activeThumbColor: AppColors.green,
                          activeTrackColor: Colors.white,
                          inactiveThumbColor: Colors.white,
                          inactiveTrackColor: const Color(0x66FFFFFF),
                          trackOutlineColor:
                              const WidgetStatePropertyAll(Colors.transparent),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                  const Text('Share with',
                      style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: AppColors.muted)),
                  const SizedBox(height: 8),
                  if (rooms.isEmpty)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 12),
                      child: Text('No one yet. Add a person first.',
                          style: TextStyle(color: AppColors.muted)),
                    )
                  else
                    Container(
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(18),
                        border: Border.all(color: _line),
                      ),
                      clipBehavior: Clip.antiAlias,
                      child: Column(
                        children: [
                          for (var i = 0; i < rooms.length; i++)
                            _row(
                              leading: rooms[i].group
                                  ? _groupBox(const [
                                      Color(0xFF3D4F8F),
                                      AppColors.green,
                                      AppColors.ink,
                                    ][i % 3])
                                  : _initialsBox(rooms[i].name),
                              title: rooms[i].name,
                              subtitle: Privacy.roomOn(rooms[i].id)
                                  ? rooms[i].subtitle
                                  : '${rooms[i].subtitle.split(' \u00b7 ').first} \u00b7 off',
                              trailing: _switch(Privacy.roomOn(rooms[i].id),
                                  (v) async {
                                await Privacy.setRoom(rooms[i].id, v);
                                if (mounted) setState(() {});
                              }),
                              last: i == rooms.length - 1,
                            ),
                        ],
                      ),
                    ),
                  if (groupCount == 0 && rooms.isNotEmpty) const SizedBox.shrink(),
                  const SizedBox(height: 16),
                  const Text('Accuracy and battery',
                      style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: AppColors.muted)),
                  const SizedBox(height: 8),
                  Container(
                    height: 48,
                    padding: const EdgeInsets.all(4),
                    decoration: BoxDecoration(
                      color: AppColors.sand,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Row(
                      children: [
                        for (final entry in const {
                          Accuracy.precise: 'Precise',
                          Accuracy.balanced: 'Balanced',
                          Accuracy.saver: 'Battery saver',
                        }.entries)
                          Expanded(
                            child: GestureDetector(
                              onTap: () async {
                                await Privacy.setAccuracy(entry.key);
                                if (mounted) setState(() {});
                              },
                              child: Container(
                                margin: const EdgeInsets.symmetric(horizontal: 2),
                                alignment: Alignment.center,
                                decoration: BoxDecoration(
                                  color: Privacy.accuracy == entry.key
                                      ? Colors.white
                                      : Colors.transparent,
                                  borderRadius: BorderRadius.circular(11),
                                  boxShadow: Privacy.accuracy == entry.key
                                      ? const [
                                          BoxShadow(
                                              color: Color(0x2614201F),
                                              blurRadius: 3,
                                              offset: Offset(0, 1))
                                        ]
                                      : null,
                                ),
                                child: Text(
                                  entry.value,
                                  style: TextStyle(
                                    fontSize: 13,
                                    fontWeight: Privacy.accuracy == entry.key
                                        ? FontWeight.w600
                                        : FontWeight.w500,
                                    color: Privacy.accuracy == entry.key
                                        ? AppColors.ink
                                        : AppColors.muted,
                                  ),
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    'Updates about every 5 seconds while you move, and less often when you stop.',
                    style: TextStyle(fontSize: 12, color: AppColors.muted),
                  ),
                  const SizedBox(height: 16),
                  Container(
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(color: _line),
                    ),
                    child: _row(
                      leading: const SizedBox.shrink(),
                      title: 'Auto-stop after 8 hours',
                      subtitle: 'Prevents sharing by accident',
                      last: true,
                      trailing: _switch(Privacy.autoStop, (v) async {
                        await Privacy.setAutoStop(v);
                        if (mounted) setState(() {});
                      }),
                    ),
                  ),
                  const SizedBox(height: 16),
                  OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size.fromHeight(56),
                      foregroundColor: AppColors.ink,
                      side: const BorderSide(color: AppColors.ink, width: 1.5),
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(16)),
                      textStyle: const TextStyle(
                          fontSize: 16, fontWeight: FontWeight.w600),
                    ),
                    onPressed: () async {
                      await Privacy.pauseForOneHour();
                      if (mounted) setState(() {});
                    },
                    icon: const Icon(Icons.pause, size: 22),
                    label: Text(paused
                        ? 'Paused until ${_clock(Privacy.pausedUntil!)}'
                        : 'Pause all sharing for 1 hour'),
                  ),
                ],
              );
            },
          );
        },
      ),
    );
  }

  String _clock(DateTime t) {
    final h = t.hour % 12 == 0 ? 12 : t.hour % 12;
    final m = t.minute.toString().padLeft(2, '0');
    return '$h:$m ${t.hour >= 12 ? 'PM' : 'AM'}';
  }
}

class _Room {
  _Room(this.id, this.name, this.subtitle, this.group);

  final String id;
  final String name;
  final String subtitle;
  final bool group;
}
