// ignore_for_file: deprecated_member_use, use_build_context_synchronously
import 'dart:convert';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import 'core_db.dart';
import 'theme_hud_papyrus.dart';

class ProtocolLibrary extends StatefulWidget {
  const ProtocolLibrary({super.key, required this.protocols, required this.onChanged});
  final List<Map<String, dynamic>> protocols;
  final Future<void> Function() onChanged;

  @override
  State<ProtocolLibrary> createState() => _ProtocolLibraryState();
}

class _ProtocolLibraryState extends State<ProtocolLibrary> {
  String selectedId = '';
  String lang = 'bn';
  int tab = 0;
  final _search = TextEditingController();
  String q = '';

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 4, 12, 0),
      child: HudFrame(
        padding: const EdgeInsets.all(14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          LayoutBuilder(builder: (context, c) {
            final compact = c.maxWidth < 800;
            final head = const Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('CLINICAL PROTOCOL LIBRARY', style: TextStyle(color: HudPalette.gold, fontSize: 16, fontWeight: FontWeight.w900, letterSpacing: 1.1)),
              SizedBox(height: 2),
              Text('Bangla + English rehab protocols • local custom chapters • image upload', style: TextStyle(color: Color(0xFF9BCFCC), fontSize: 11)),
            ]);
            final actions = Wrap(spacing: 8, runSpacing: 8, children: [
              HudButton(label: lang == 'bn' ? 'বাংলা' : 'English', primary: false, icon: Icons.translate, onPressed: () => setState(() => lang = lang == 'bn' ? 'en' : 'bn')),
              GoldButton(label: 'Add Custom Chapter', icon: Icons.add, onPressed: _addCustomDialog),
            ]);
            if (compact) return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [head, const SizedBox(height: 10), actions]);
            return Row(children: [Expanded(child: head), actions]);
          }),
          const SizedBox(height: 12),
          Expanded(
            child: FutureBuilder<List<Map<String, Object?>>>(
              future: CoreDb.instance.listCustomProtocols(),
              builder: (context, snap) {
                final customs = snap.data ?? [];
                final all = <Map<String, dynamic>>[
                  ...widget.protocols,
                  ...customs.map(_customToProtocol),
                ];
                final filtered = all.where((p) {
                  if (q.trim().isEmpty) return true;
                  final hay = '${p['name_en']} ${p['name_bn']} ${p['diagnosisKey']}'.toLowerCase();
                  return hay.contains(q.toLowerCase());
                }).toList();
                if (selectedId.isEmpty && filtered.isNotEmpty) selectedId = filtered.first['id'].toString();
                final selected = filtered.where((p) => p['id'].toString() == selectedId).toList();
                final sel = selected.isNotEmpty ? selected.first : (filtered.isNotEmpty ? filtered.first : null);
                return LayoutBuilder(builder: (context, c) {
                  final wide = c.maxWidth >= 860;
                  final list = _protocolList(filtered, wide);
                  final detail = sel == null ? _empty('No protocol selected.') : _protocolDetail(sel);
                  if (wide) {
                    return Row(children: [SizedBox(width: 300, child: list), const SizedBox(width: 12), Expanded(child: detail)]);
                  }
                  return Column(children: [SizedBox(height: 220, child: list), const SizedBox(height: 10), Expanded(child: detail)]);
                });
              },
            ),
          ),
        ]),
      ),
    );
  }

  Map<String, dynamic> _customToProtocol(Map<String, Object?> row) {
    final payload = _safeMap(row['payload_json']);
    return {
      'id': row['id'],
      'name_en': row['name_en'],
      'name_bn': row['name_bn'],
      'diagnosisKey': row['diagnosis_key'],
      'overview': payload['overview'] ?? {'en': '', 'bn': ''},
      'steps': payload['steps'] ?? [],
      'modalities': payload['modalities'] ?? {'en': '', 'bn': ''},
      'redFlags': payload['redFlags'] ?? [],
      'homeChart': payload['homeChart'] ?? {'en': '', 'bn': ''},
      'image_path': row['image_path'] ?? '',
      'isCustom': true,
    };
  }

  Map<String, dynamic> _safeMap(Object? v) {
    if (v is Map<String, dynamic>) return v;
    if (v is String && v.isNotEmpty) {
      try { final d = jsonDecode(v); if (d is Map) return Map<String, dynamic>.from(d); } catch (_) {}
    }
    return {};
  }

  Widget _protocolList(List<Map<String, dynamic>> items, bool wide) {
    return Column(children: [
      TextField(
        controller: _search,
        style: const TextStyle(color: HudPalette.ink),
        decoration: const InputDecoration(labelText: 'Search protocol / diagnosis', prefixIcon: Icon(Icons.search, color: HudPalette.inkMuted)),
        onChanged: (v) => setState(() => q = v),
      ),
      const SizedBox(height: 8),
      Expanded(
        child: items.isEmpty
            ? _empty('No protocols found.')
            : ListView.separated(
                itemCount: items.length,
                separatorBuilder: (_, __) => const SizedBox(height: 8),
                itemBuilder: (context, i) {
                  final p = items[i];
                  final active = p['id'].toString() == selectedId;
                  return InkWell(
                    onTap: () => setState(() => selectedId = p['id'].toString()),
                    child: PapyrusCard(
                      padding: const EdgeInsets.all(10),
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(lang == 'bn' ? (p['name_bn'] ?? p['name_en']).toString() : (p['name_en'] ?? '').toString(), style: TextStyle(color: active ? HudPalette.cyan : HudPalette.ink, fontWeight: FontWeight.w800, fontSize: 13)),
                        const SizedBox(height: 2),
                        Text(p['diagnosisKey']?.toString() ?? '', style: const TextStyle(color: HudPalette.inkMuted, fontSize: 10)),
                        if (p['isCustom'] == true) const Padding(padding: EdgeInsets.only(top: 4), child: StatusChip('CUSTOM', color: HudPalette.gold)),
                      ]),
                    ),
                  );
                },
              ),
      ),
    ]);
  }

  Widget _protocolDetail(Map<String, dynamic> p) {
    final tabs = ['Overview', 'Exercises', 'EMS/IFT/UST', 'Red Flags', 'Home Chart'];
    return PapyrusCard(
      padding: const EdgeInsets.all(12),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text((p['name_en'] ?? '').toString(), style: const TextStyle(color: HudPalette.ink, fontSize: 16, fontWeight: FontWeight.w900)),
            Text((p['name_bn'] ?? '').toString(), style: const TextStyle(color: HudPalette.cyan, fontSize: 13, fontWeight: FontWeight.w700)),
          ])),
          if (p['isCustom'] == true)
            IconButton(
              tooltip: 'Delete custom chapter',
              icon: const Icon(Icons.delete_outline, color: HudPalette.danger),
              onPressed: () async { await CoreDb.instance.deleteCustomProtocol(p['id'].toString()); setState(() {}); widget.onChanged(); },
            ),
        ]),
        const SizedBox(height: 8),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(children: List.generate(tabs.length, (i) {
            final active = tab == i;
            return Padding(
              padding: const EdgeInsets.only(right: 6),
              child: ChoiceChip(
                label: Text(tabs[i], style: const TextStyle(fontSize: 11)),
                selected: active,
                onSelected: (_) => setState(() => tab = i),
                selectedColor: HudPalette.gold,
                backgroundColor: HudPalette.parchmentAlt,
                labelStyle: TextStyle(color: active ? Colors.black : HudPalette.ink, fontWeight: FontWeight.w700),
                side: BorderSide(color: active ? HudPalette.gold : HudPalette.inkMuted.withValues(alpha: 0.4)),
              ),
            );
          })),
        ),
        const SizedBox(height: 10),
        Expanded(child: SingleChildScrollView(child: _tabBody(p))),
      ]),
    );
  }

  Widget _tabBody(Map<String, dynamic> p) {
    final isBn = lang == 'bn';
    switch (tab) {
      case 0:
        final ov = p['overview'] as Map? ?? {};
        return _textBlock(isBn ? (ov['bn'] ?? ov['en'] ?? '') : (ov['en'] ?? ov['bn'] ?? ''));
      case 1:
        final steps = (p['steps'] as List? ?? []);
        return Column(children: steps.asMap().entries.map((e) {
          final m = e.value as Map? ?? {};
          final t = isBn ? (m['bn'] ?? m['en'] ?? '') : (m['en'] ?? m['bn'] ?? '');
          return Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Container(width: 24, height: 24, alignment: Alignment.center, decoration: BoxDecoration(color: HudPalette.cyan.withValues(alpha: 0.15), borderRadius: BorderRadius.circular(12), border: Border.all(color: HudPalette.cyan)), child: Text('${e.key + 1}', style: const TextStyle(color: HudPalette.cyan, fontSize: 11, fontWeight: FontWeight.w800))),
              const SizedBox(width: 8),
              Expanded(child: Text(t.toString(), style: const TextStyle(color: HudPalette.ink, fontSize: 12, height: 1.4))),
            ]),
          );
        }).toList());
      case 2:
        final mod = p['modalities'];
        if (mod is Map) return _textBlock(isBn ? (mod['bn'] ?? mod['en'] ?? '') : (mod['en'] ?? mod['bn'] ?? ''));
        return _textBlock(mod?.toString() ?? '-');
      case 3:
        final flags = (p['redFlags'] as List? ?? []);
        return Column(children: flags.map((f) {
          final m = f as Map? ?? {};
          final t = isBn ? (m['bn'] ?? m['en'] ?? '') : (m['en'] ?? m['bn'] ?? '');
          return Container(
            margin: const EdgeInsets.only(bottom: 8),
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(color: HudPalette.danger.withValues(alpha: 0.08), borderRadius: BorderRadius.circular(8), border: Border.all(color: HudPalette.danger.withValues(alpha: 0.5))),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Icon(Icons.warning_amber_rounded, color: HudPalette.danger, size: 18),
              const SizedBox(width: 8),
              Expanded(child: Text(t.toString(), style: const TextStyle(color: HudPalette.ink, fontSize: 12))),
            ]),
          );
        }).toList());
      case 4:
        final hc = p['homeChart'] as Map? ?? {};
        final img = (p['image_path'] ?? '').toString();
        return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          _textBlock(isBn ? (hc['bn'] ?? hc['en'] ?? '') : (hc['en'] ?? hc['bn'] ?? '')),
          if (img.isNotEmpty && !kIsWeb) ...[
            const SizedBox(height: 10),
            Text('Attached image: ${img.split(RegExp(r'[\\/]+')).last}', style: const TextStyle(color: HudPalette.inkMuted, fontSize: 11)),
          ],
        ]);
      default:
        return const SizedBox.shrink();
    }
  }

  Widget _textBlock(String text) {
    return Text(text.toString().isEmpty ? '-' : text.toString(), style: const TextStyle(color: HudPalette.ink, fontSize: 13, height: 1.55));
  }

  Widget _empty(String text) => Center(child: PapyrusCard(padding: const EdgeInsets.all(16), child: Text(text, style: const TextStyle(color: HudPalette.inkMuted))));

  Future<void> _addCustomDialog() async {
    final nameEn = TextEditingController();
    final nameBn = TextEditingController();
    final diag = TextEditingController();
    final overview = TextEditingController();
    final steps = TextEditingController();
    final modality = TextEditingController();
    final redFlags = TextEditingController();
    final home = TextEditingController();
    String imagePath = '';
    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(builder: (ctx, setS) {
        return AlertDialog(
          backgroundColor: HudPalette.canvasAlt,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10), side: const BorderSide(color: HudPalette.gold)),
          title: const Text('Add Custom Protocol Chapter', style: TextStyle(color: HudPalette.gold, fontWeight: FontWeight.w800)),
          content: SizedBox(width: 520, child: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, children: [
            _f(nameEn, 'Name (English)'),
            const SizedBox(height: 8),
            _f(nameBn, 'Name (Bangla)'),
            const SizedBox(height: 8),
            _f(diag, 'Diagnosis key (e.g. knee oa)'),
            const SizedBox(height: 8),
            _f(overview, 'Overview', lines: 3),
            const SizedBox(height: 8),
            _f(steps, 'Steps (one per line)'), 
            const SizedBox(height: 8),
            _f(modality, 'EMS/IFT/UST settings & electrode placement', lines: 3),
            const SizedBox(height: 8),
            _f(redFlags, 'Red flags (one per line)', lines: 2),
            const SizedBox(height: 8),
            _f(home, 'Home chart / advice', lines: 2),
            const SizedBox(height: 10),
            Row(children: [
              HudButton(label: imagePath.isEmpty ? 'Upload Image' : 'Image Selected', primary: false, icon: Icons.image_outlined, onPressed: () async {
                final res = await FilePicker.platform.pickFiles(type: FileType.image);
                if (res != null && res.files.single.path != null) {
                  setS(() => imagePath = res.files.single.path!);
                }
              }),
              const SizedBox(width: 8),
              Expanded(child: Text(imagePath.isEmpty ? 'No image' : imagePath.split('/').last, style: const TextStyle(color: Colors.white70, fontSize: 11), overflow: TextOverflow.ellipsis)),
            ]),
          ]))),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel', style: TextStyle(color: Colors.white70))),
            GoldButton(label: 'Save Chapter', onPressed: () async {
              if (nameEn.text.trim().isEmpty) return;
              final row = <String, Object?>{
                'id': CoreDb.instance.newId(),
                'name_en': nameEn.text.trim(),
                'name_bn': nameBn.text.trim(),
                'diagnosis_key': diag.text.trim().toLowerCase(),
                'payload_json': jsonEncode({
                  'overview': {'en': overview.text.trim(), 'bn': overview.text.trim()},
                  'steps': steps.text.split('\n').where((e) => e.trim().isNotEmpty).map((e) => {'en': e.trim(), 'bn': e.trim()}).toList(),
                  'modalities': {'en': modality.text.trim(), 'bn': modality.text.trim()},
                  'redFlags': redFlags.text.split('\n').where((e) => e.trim().isNotEmpty).map((e) => {'en': e.trim(), 'bn': e.trim()}).toList(),
                  'homeChart': {'en': home.text.trim(), 'bn': home.text.trim()},
                }),
                'image_path': imagePath,
                'created_at': CoreDb.instance.nowIso(),
              };
              await CoreDb.instance.saveCustomProtocol(row);
              if (ctx.mounted) Navigator.pop(ctx);
              setState(() {});
              widget.onChanged();
            }),
          ],
        );
      }),
    );
  }

  Widget _f(TextEditingController c, String label, {int lines = 1}) {
    return TextField(controller: c, maxLines: lines, style: const TextStyle(color: HudPalette.ink), decoration: InputDecoration(labelText: label));
  }
}

class ResearchLab extends StatelessWidget {
  const ResearchLab({super.key, required this.protocols});
  final List<Map<String, dynamic>> protocols;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 4, 12, 0),
      child: HudFrame(
        padding: const EdgeInsets.all(14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          LayoutBuilder(builder: (context, c) {
            final compact = c.maxWidth < 700;
            final head = const Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('CLINICAL THESIS & REVENUE ANALYTICS LAB', style: TextStyle(color: HudPalette.gold, fontSize: 16, fontWeight: FontWeight.w900, letterSpacing: 1.1)),
              SizedBox(height: 2),
              Text('Recovery metrics • modality performance • anonymized CSV/JSON export', style: TextStyle(color: Color(0xFF9BCFCC), fontSize: 11)),
            ]);
            final btn = GoldButton(label: 'Export Anonymized', icon: Icons.download_rounded, onPressed: () => _export(context));
            if (compact) return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [head, const SizedBox(height: 10), btn]);
            return Row(children: [Expanded(child: head), btn]);
          }),
          const SizedBox(height: 12),
          Expanded(
            child: FutureBuilder<List<Map<String, Object?>>>(
              future: CoreDb.instance.researchRows(),
              builder: (context, snap) {
                final rows = snap.data ?? [];
                if (snap.connectionState == ConnectionState.waiting) return const Center(child: CircularProgressIndicator(color: HudPalette.cyan));
                if (rows.isEmpty) return Center(child: PapyrusCard(padding: const EdgeInsets.all(16), child: const Text('No analytics data yet. Complete treatment sessions to populate recovery metrics.', style: TextStyle(color: HudPalette.inkMuted))));
                final byProtocol = <String, List<Map<String, Object?>>>{};
                final byModality = <String, List<Map<String, Object?>>>{};
                for (final r in rows) {
                  final p = (r['protocol_id'] ?? 'unknown').toString();
                  final m = (r['modality'] ?? 'unknown').toString();
                  byProtocol.putIfAbsent(p, () => []).add(r);
                  byModality.putIfAbsent(m, () => []).add(r);
                }
                return ListView(children: [
                  const SectionTitle('Recovery by Protocol', color: HudPalette.cyan),
                  const SizedBox(height: 8),
                  ...byProtocol.entries.map((e) => _barRow(_protocolName(e.key), _avg(e.value.map((x) => (x['recovery_percent'] as num?)?.toDouble() ?? 0)), '${e.value.length} sessions')),
                  const SizedBox(height: 14),
                  const SectionTitle('Modality Performance (Avg Recovery %)', color: HudPalette.gold),
                  const SizedBox(height: 8),
                  ...byModality.entries.map((e) => _barRow(e.key.isEmpty ? 'Unspecified' : e.key, _avg(e.value.map((x) => (x['recovery_percent'] as num?)?.toDouble() ?? 0)), '${e.value.length} uses')),
                  const SizedBox(height: 14),
                  const SectionTitle('Recent Anonymized Records', color: HudPalette.cyan),
                  const SizedBox(height: 8),
                  ...rows.take(20).map((r) => PapyrusCard(
                        padding: const EdgeInsets.all(10),
                        margin: const EdgeInsets.only(bottom: 8),
                        child: Text('Age ${r['age']} • ${r['gender']} • ${(r['diagnosis'] ?? '-')} • Protocol ${(r['protocol_id'] ?? '-')} • VAS ${(r['pain_before'])}->${(r['pain_after'])} • Recovery ${r['recovery_percent']}%', style: const TextStyle(color: HudPalette.ink, fontSize: 11)),
                      )),
                ]);
              },
            ),
          ),
        ]),
      ),
    );
  }

  String _protocolName(String id) {
    for (final p in protocols) {
      if (p['id'].toString() == id) return (p['name_en'] ?? id).toString();
    }
    return id.isEmpty ? 'Unspecified' : id;
  }

  double _avg(Iterable<double> values) {
    final list = values.toList();
    if (list.isEmpty) return 0;
    return list.reduce((a, b) => a + b) / list.length;
  }

  Widget _barRow(String label, double value, String trailing) {
    final v = value.clamp(0, 100);
    return PapyrusCard(
      padding: const EdgeInsets.all(10),
      margin: const EdgeInsets.only(bottom: 8),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [Expanded(child: Text(label, style: const TextStyle(color: HudPalette.ink, fontWeight: FontWeight.w700, fontSize: 12))), Text('${v.toStringAsFixed(0)}%  •  $trailing', style: const TextStyle(color: HudPalette.inkMuted, fontSize: 11))]),
        const SizedBox(height: 6),
        ClipRRect(
          borderRadius: BorderRadius.circular(6),
          child: LinearProgressIndicator(value: v / 100, minHeight: 10, backgroundColor: HudPalette.inkMuted.withValues(alpha: 0.15), valueColor: const AlwaysStoppedAnimation<Color>(HudPalette.cyan)),
        ),
      ]),
    );
  }

  Future<void> _export(BuildContext context) async {
    final rows = await CoreDb.instance.researchRows();
    final anon = rows.map((r) => {
      'age': r['age'],
      'gender': r['gender'],
      'diagnosis': r['diagnosis'],
      'protocol_id': r['protocol_id'],
      'modality': r['modality'],
      'pain_before': r['pain_before'],
      'pain_after': r['pain_after'],
      'recovery_percent': r['recovery_percent'],
      'sessions_count': r['sessions_count'],
      'date': (r['created_at'] ?? '').toString().split('T').first,
    }).toList();

    final jsonStr = const JsonEncoder.withIndent('  ').convert(anon);
    final csv = _toCsv(anon);
    if (kIsWeb) {
      await showDialog<void>(context: context, builder: (ctx) => AlertDialog(
        backgroundColor: HudPalette.canvasAlt,
        title: const Text('Anonymized Export (Copy)', style: TextStyle(color: HudPalette.gold)),
        content: SizedBox(width: 520, height: 320, child: SingleChildScrollView(child: SelectableText(jsonStr, style: const TextStyle(color: Colors.white70, fontSize: 11)))),
        actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Close'))],
      ));
      return;
    }
    final base = 'alshefa_research_${DateTime.now().millisecondsSinceEpoch}';
    final bytes = Uint8List.fromList(utf8.encode(jsonStr));
    await FilePicker.platform.saveFile(dialogTitle: 'Save Research JSON', fileName: '$base.json', type: FileType.custom, allowedExtensions: ['json'], bytes: bytes);
    final bytesCsv = Uint8List.fromList(utf8.encode(csv));
    await FilePicker.platform.saveFile(dialogTitle: 'Save Research CSV', fileName: '$base.csv', type: FileType.custom, allowedExtensions: ['csv'], bytes: bytesCsv);
    if (!context.mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    messenger.showSnackBar(const SnackBar(content: Text('Anonymized research export ready (JSON/CSV).')));

  }

  String _toCsv(List<Map<String, dynamic>> rows) {
    if (rows.isEmpty) return '';
    final headers = rows.first.keys.toList();
    final buf = StringBuffer();
    buf.writeln(headers.join(','));
    for (final r in rows) {
      buf.writeln(headers.map((h) {
        final v = (r[h] ?? '').toString().replaceAll('"', '""');
        return '"$v"';
      }).join(','));
    }
    return buf.toString();
  }
}
