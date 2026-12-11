// ignore_for_file: deprecated_member_use
import 'dart:convert';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import 'core_db.dart';
import 'stark_hud_shell.dart';

class ProtocolGuideScreen extends StatefulWidget {
  const ProtocolGuideScreen({super.key, required this.protocols, required this.onChanged});
  final List<Map<String, dynamic>> protocols;
  final Future<void> Function() onChanged;
  @override
  State<ProtocolGuideScreen> createState() => _ProtocolGuideScreenState();
}

class _ProtocolGuideScreenState extends State<ProtocolGuideScreen> {
  final _q = TextEditingController();
  String query = '';
  String? selectedCode;
  int tab = 0;
  String lang = 'bn';

  @override
  void dispose() { _q.dispose(); super.dispose(); }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<List<Map<String, Object?>>>(
      future: CoreDb.instance.listCustomProtocols(),
      builder: (context, snap) {
        final custom = (snap.data ?? []).map(_customToProtocol).toList();
        final all = [...widget.protocols, ...custom];
        final filtered = all.where((p) {
          final s = query.trim().toLowerCase();
          if (s.isEmpty) return true;
          final hay = '${p['code']} ${p['id']} ${p['name_en']} ${p['name_bn']} ${p['diagnosisKey']}'.toLowerCase();
          return hay.contains(s);
        }).toList();
        selectedCode ??= filtered.isNotEmpty ? (filtered.first['code'] ?? filtered.first['id']).toString() : null;
        Map<String,dynamic>? selected;
        for (final p in filtered) { if ((p['code']??p['id']).toString() == selectedCode) { selected = p; break; } }
        selected ??= filtered.isNotEmpty ? filtered.first : null;
        return Column(children: [
          Row(children: [
            Expanded(child: TextField(
              controller: _q,
              style: const TextStyle(color: StarkColors.text, fontSize: 13),
              decoration: InputDecoration(
                hintText: 'Search name / P-01 ... P-125',
                hintStyle: const TextStyle(color: StarkColors.muted, fontSize: 12),
                prefixIcon: const Icon(Icons.search, color: StarkColors.cyan, size: 18),
                filled: true, fillColor: const Color(0xFF0A1A1E),
                enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: const BorderSide(color: Color(0xFF1E4A52))),
                focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: const BorderSide(color: StarkColors.cyan)),
                isDense: true,
              ),
              onChanged: (v) => setState(() { query = v; selectedCode = null; }),
            )),
            const SizedBox(width: 8),
            _miniBtn(lang == 'bn' ? 'BN' : 'EN', () => setState(() => lang = lang=='bn'?'en':'bn')),
            const SizedBox(width: 6),
            _miniBtn('+ CUSTOM', () => _addCustom(context)),
          ]),
          const SizedBox(height: 8),
          Expanded(child: LayoutBuilder(builder: (context, c) {
            final wide = c.maxWidth > 760;
            final list = _buildList(filtered);
            final detail = selected == null ? const Center(child: Text('No protocol found', style: TextStyle(color: StarkColors.muted))) : _buildDetail(selected);
            if (wide) return Row(children: [SizedBox(width: 280, child: list), const SizedBox(width: 8), Expanded(child: detail)]);
            return Column(children: [SizedBox(height: 180, child: list), const SizedBox(height: 8), Expanded(child: detail)]);
          })),
        ]);
      },
    );
  }

  Widget _miniBtn(String label, VoidCallback onTap) => InkWell(onTap: onTap, child: Container(padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10), decoration: BoxDecoration(border: Border.all(color: StarkColors.gold.withOpacity(0.7)), borderRadius: BorderRadius.circular(8), color: const Color(0x2200E5FF)), child: Text(label, style: const TextStyle(color: StarkColors.gold, fontSize: 10, fontWeight: FontWeight.w800))));

  Widget _buildList(List<Map<String,dynamic>> items) {
    return HudCard(
      padding: const EdgeInsets.all(6),
      child: ListView.builder(
        itemCount: items.length,
        itemBuilder: (context, i) {
          final p = items[i];
          final code = (p['code'] ?? p['id']).toString();
          final active = code == selectedCode;
          return InkWell(
            onTap: () => setState(() => selectedCode = code),
            child: Container(
              margin: const EdgeInsets.only(bottom: 4),
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(color: active ? const Color(0x3300E5FF) : const Color(0x1100E5FF), borderRadius: BorderRadius.circular(6), border: Border.all(color: active ? StarkColors.cyan : Colors.transparent)),
              child: Row(children: [
                Text(code, style: const TextStyle(color: StarkColors.gold, fontSize: 10, fontWeight: FontWeight.w800)),
                const SizedBox(width: 8),
                Expanded(child: Text(lang=='bn' ? (p['name_bn']??p['name_en']).toString() : (p['name_en']??'').toString(), maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(color: StarkColors.text, fontSize: 11))),
              ]),
            ),
          );
        },
      ),
    );
  }

  Widget _buildDetail(Map<String,dynamic> p) {
    final tabs = ['Overview','Exercises','Machine','Red Flags','Home Chart'];
    return HudCard(
      padding: const EdgeInsets.all(10),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('${p['code'] ?? p['id']}  •  ${(p['name_en'] ?? '').toString()}', style: const TextStyle(color: StarkColors.cyan, fontSize: 13, fontWeight: FontWeight.w800)),
        Text((p['name_bn'] ?? '').toString(), style: const TextStyle(color: StarkColors.gold, fontSize: 12, fontWeight: FontWeight.w700)),
        const SizedBox(height: 8),
        SingleChildScrollView(scrollDirection: Axis.horizontal, child: Row(children: List.generate(tabs.length, (i){
          final active = tab==i;
          return Padding(
            padding: const EdgeInsets.only(right: 6),
            child: InkWell(
              onTap: () => setState(() => tab = i),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                decoration: BoxDecoration(
                  color: active ? StarkColors.cyan.withOpacity(0.2) : Colors.transparent,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: active ? StarkColors.cyan : StarkColors.muted.withOpacity(0.4)),
                ),
                child: Text(tabs[i], style: TextStyle(color: active ? StarkColors.cyan : StarkColors.muted, fontSize: 10, fontWeight: FontWeight.w700)),
              ),
            ),
          );
        }))),
        const SizedBox(height: 10),
        Expanded(child: SingleChildScrollView(child: _tabBody(p))),
      ]),
    );
  }

  Widget _tabBody(Map<String,dynamic> p) {
    final isBn = lang=='bn';
    switch(tab) {
      case 0:
        final ov = p['overview'] as Map? ?? {};
        return _txt(isBn ? (ov['bn']??ov['en']??'') : (ov['en']??ov['bn']??''));
      case 1:
        final steps = (p['exercises'] as List? ?? p['steps'] as List? ?? []);
        return Column(crossAxisAlignment: CrossAxisAlignment.start, children: steps.asMap().entries.map((e){ final m=e.value as Map? ?? {}; final t=isBn?(m['bn']??m['en']??''):(m['en']??m['bn']??''); return Padding(padding: const EdgeInsets.only(bottom: 8), child: Row(crossAxisAlignment: CrossAxisAlignment.start, children:[Container(width:20,height:20,alignment:Alignment.center,decoration:BoxDecoration(shape:BoxShape.circle,border:Border.all(color:StarkColors.cyan)),child:Text('${e.key+1}',style:const TextStyle(color:StarkColors.cyan,fontSize:10))),const SizedBox(width:8),Expanded(child:_txt(t.toString()))])); }).toList());
      case 2:
        final m = p['machine'] ?? p['modalities'];
        if (m is Map) return _txt(isBn ? (m['bn']??m['en']??'') : (m['en']??m['bn']??''));
        return _txt(m?.toString()??'-');
      case 3:
        final flags = (p['redFlags'] as List? ?? []);
        return Column(children: flags.map((f){ final m=f as Map? ?? {}; final t=isBn?(m['bn']??m['en']??''):(m['en']??m['bn']??''); return Container(margin: const EdgeInsets.only(bottom:8), padding: const EdgeInsets.all(10), decoration: BoxDecoration(color: StarkColors.danger.withOpacity(0.08), borderRadius: BorderRadius.circular(8), border: Border.all(color: StarkColors.danger.withOpacity(0.5))), child: Row(crossAxisAlignment: CrossAxisAlignment.start, children:[const Icon(Icons.warning_amber_rounded,color:StarkColors.danger,size:16), const SizedBox(width:8), Expanded(child:_txt(t.toString()))])); }).toList());
      case 4:
        final hc = p['homeChart'] as Map? ?? {};
        return _txt(isBn ? (hc['bn']??hc['en']??'') : (hc['en']??hc['bn']??''));
      default: return const SizedBox.shrink();
    }
  }

  Widget _txt(String t) => Text(t.isEmpty?'-':t, style: const TextStyle(color: StarkColors.text, fontSize: 12, height: 1.55));

  Map<String,dynamic> _customToProtocol(Map<String,Object?> row) {
    final payload = _safeMap(row['payload_json']);
    return {
      'id': row['code'], 'code': row['code'], 'name_en': row['name_en'], 'name_bn': row['name_bn'], 'diagnosisKey': row['name_en'],
      'overview': payload['overview'], 'exercises': payload['exercises'], 'machine': payload['machine'], 'redFlags': payload['redFlags'], 'homeChart': payload['homeChart'],
      'image_path': row['image_path'], 'isCustom': true,
    };
  }
  Map<String,dynamic> _safeMap(Object? v){ if (v is Map<String,dynamic>) return v; if (v is String && v.isNotEmpty){ try{ final d=jsonDecode(v); if (d is Map) return Map<String,dynamic>.from(d);}catch(_){}} return {}; }

  Future<void> _addCustom(BuildContext context) async {
    final code = TextEditingController(text: 'C-${DateTime.now().millisecondsSinceEpoch % 10000}');
    final en = TextEditingController(); final bn = TextEditingController();
    final overview = TextEditingController(); final exercises = TextEditingController(); final machine = TextEditingController(); final red = TextEditingController(); final home = TextEditingController();
    String imagePath = '';
    await showDialog<void>(context: context, builder: (ctx)=>StatefulBuilder(builder: (ctx,setS){
      return AlertDialog(
        backgroundColor: const Color(0xFF0D1D22),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10), side: const BorderSide(color: StarkColors.gold)),
        title: const Text('ADD CUSTOM PROTOCOL', style: TextStyle(color: StarkColors.gold, fontWeight: FontWeight.w800, fontSize: 14)),
        content: SizedBox(width: 520, child: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, children: [
          _f(code,'Code (e.g. C-01)'), const SizedBox(height:8),
          _f(en,'Name (English)'), const SizedBox(height:8),
          _f(bn,'Name (Bangla)'), const SizedBox(height:8),
          _f(overview,'Overview',lines:3), const SizedBox(height:8),
          _f(exercises,'Exercises (one per line)',lines:3), const SizedBox(height:8),
          _f(machine,'Machine Settings (Hz/μs/min/pad)',lines:3), const SizedBox(height:8),
          _f(red,'Red Flags (one per line)',lines:2), const SizedBox(height:8),
          _f(home,'Home Chart',lines:2), const SizedBox(height:8),
          Row(children:[
            OutlinedButton.icon(onPressed: () async { final r = await FilePicker.platform.pickFiles(type: FileType.image, withData: false); if (r!=null && r.files.single.path!=null) setS(()=>imagePath=r.files.single.path!); }, icon: const Icon(Icons.image, color: StarkColors.cyan, size:16), label: const Text('Pick Image', style: TextStyle(color: StarkColors.cyan))),
            const SizedBox(width:8), Expanded(child: Text(imagePath.isEmpty?'No image':imagePath.split(RegExp(r'[\\/]')).last, style: const TextStyle(color: StarkColors.muted, fontSize:10), overflow: TextOverflow.ellipsis)),
          ]),
        ]))),
        actions: [
          TextButton(onPressed: ()=>Navigator.pop(ctx), child: const Text('Cancel', style: TextStyle(color: StarkColors.muted))),
          ElevatedButton(style: ElevatedButton.styleFrom(backgroundColor: StarkColors.gold, foregroundColor: Colors.black), onPressed: () async {
            if (en.text.trim().isEmpty) return;
            final row = <String,Object?>{
              'id': CoreDb.instance.newId(), 'code': code.text.trim().isEmpty ? 'C-00' : code.text.trim(), 'name_en': en.text.trim(), 'name_bn': bn.text.trim(),
              'payload_json': jsonEncode({
                'overview': {'en': overview.text.trim(), 'bn': overview.text.trim()},
                'exercises': exercises.text.split('\n').where((e)=>e.trim().isNotEmpty).map((e)=>{'en':e.trim(),'bn':e.trim()}).toList(),
                'machine': {'en': machine.text.trim(), 'bn': machine.text.trim()},
                'redFlags': red.text.split('\n').where((e)=>e.trim().isNotEmpty).map((e)=>{'en':e.trim(),'bn':e.trim()}).toList(),
                'homeChart': {'en': home.text.trim(), 'bn': home.text.trim()},
              }),
              'image_path': imagePath, 'created_at': CoreDb.instance.nowIso(),
            };
            await CoreDb.instance.saveCustomProtocol(row);
            if (ctx.mounted) Navigator.pop(ctx);
            setState((){}); widget.onChanged();
          }, child: const Text('SAVE')),
        ],
      );
    }));
  }

  Widget _f(TextEditingController c, String label, {int lines=1}) => TextField(controller:c, maxLines:lines, style: const TextStyle(color:StarkColors.text,fontSize:12), decoration: InputDecoration(labelText: label, labelStyle: const TextStyle(color: StarkColors.muted, fontSize:11), filled:true, fillColor: const Color(0xFF08161A), enabledBorder: OutlineInputBorder(borderSide: const BorderSide(color: Color(0xFF1E4A52)), borderRadius: BorderRadius.circular(6)), focusedBorder: OutlineInputBorder(borderSide: const BorderSide(color: StarkColors.cyan), borderRadius: BorderRadius.circular(6)), isDense:true));
}


class ResearchExportScreen extends StatelessWidget {
  const ResearchExportScreen({super.key});
  @override
  Widget build(BuildContext context) {
    return FutureBuilder<List<Map<String,Object?>>>(
      future: CoreDb.instance.allSessions(),
      builder: (context, snap) {
        final rows = snap.data ?? [];
        final completed = rows.where((r)=> (r['completed'] as int? ?? 0)==1).toList();
        final total = completed.length;
        final avgRecovery = total==0?0: completed.map((r)=> (r['recovery_percent'] as num).toDouble()).reduce((a,b)=>a+b)/total;
        final avgPain = total==0?0: completed.map((r)=> (r['vas_pain'] as num).toDouble()).reduce((a,b)=>a+b)/total;
        return ListView(children: [
          const HudSectionTitle('THERAPY RESEARCH & ANALYTICS (ANONYMIZED)', color: StarkColors.gold),
          const SizedBox(height: 10),
          Wrap(spacing: 10, runSpacing: 10, children: [
            SizedBox(width: 180, child: HudMetricCard(label: 'COMPLETED SESSIONS', value: '$total', color: StarkColors.cyan, icon: Icons.check_circle_outline)),
            SizedBox(width: 180, child: HudMetricCard(label: 'AVG RECOVERY', value: '${avgRecovery.toStringAsFixed(0)}%', color: StarkColors.success, icon: Icons.trending_up)),
            SizedBox(width: 180, child: HudMetricCard(label: 'AVG VAS PAIN', value: avgPain.toStringAsFixed(1), color: StarkColors.amber, icon: Icons.speed)),
          ]),
          const SizedBox(height: 14),
          HudCard(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('Export excludes patient name and phone number.', style: TextStyle(color: StarkColors.muted, fontSize: 11)),
            const SizedBox(height: 10),
            Wrap(spacing: 10, runSpacing: 10, children: [
              ElevatedButton.icon(style: ElevatedButton.styleFrom(backgroundColor: StarkColors.gold, foregroundColor: Colors.black), onPressed: ()=>_export(context, false), icon: const Icon(Icons.download), label: const Text('EXPORT JSON')),
              OutlinedButton.icon(style: OutlinedButton.styleFrom(foregroundColor: StarkColors.cyan, side: const BorderSide(color: StarkColors.cyan)), onPressed: ()=>_export(context, true), icon: const Icon(Icons.table_view), label: const Text('EXPORT CSV')),
            ]),
          ])),
          const SizedBox(height: 12),
          const HudSectionTitle('ANONYMIZED SESSION RECORDS'),
          const SizedBox(height: 8),
          ...completed.take(100).map((r)=>HudCard(padding: const EdgeInsets.all(10), borderColor: StarkColors.cyan.withOpacity(0.3), child: Text('${r['session_date']} • ${r['patient_code']} • ${r['diagnosis']} • ${r['protocol_code']} • VAS ${r['vas_pain']}/10 • Recovery ${r['recovery_percent']}% • ${r['payment_status']}', style: const TextStyle(color: StarkColors.text, fontSize: 11)))).map((w)=>Padding(padding: const EdgeInsets.only(bottom:6), child:w)),
        ]);
      },
    );
  }

  Future<void> _export(BuildContext context, bool csv) async {
    final rows = await CoreDb.instance.allSessions();
    final anon = rows.map((r)=> {
      'patient_code': r['patient_code'],
      'diagnosis': r['diagnosis'],
      'protocol_code': r['protocol_code'],
      'session_no': r['session_no'],
      'session_date': r['session_date'],
      'vas_pain': r['vas_pain'],
      'recovery_percent': r['recovery_percent'],
      'pain_area': r['pain_area'],
      'bill_amount': r['bill_amount'],
      'paid_amount': r['paid_amount'],
      'due_amount': r['due_amount'],
      'discount_amount': r['discount_amount'],
      'payment_status': r['payment_status'],
      'completed': r['completed'],
    }).toList();
    final name = 'alshefa_research_${DateTime.now().millisecondsSinceEpoch}';
    if (csv) {
      final headers = anon.isEmpty ? <String>[] : anon.first.keys.toList();
      final buf = StringBuffer()..writeln(headers.join(','));
      for (final r in anon) { buf.writeln(headers.map((h){ final v='${r[h] ?? ''}'.replaceAll('"','""'); return '"$v"'; }).join(',')); }
      final bytes = Uint8List.fromList(utf8.encode(buf.toString()));
      await FilePicker.platform.saveFile(dialogTitle:'Save Research CSV', fileName:'$name.csv', type: FileType.custom, allowedExtensions:['csv'], bytes: bytes);
    } else {
      final bytes = Uint8List.fromList(utf8.encode(const JsonEncoder.withIndent('  ').convert(anon)));
      await FilePicker.platform.saveFile(dialogTitle:'Save Research JSON', fileName:'$name.json', type: FileType.custom, allowedExtensions:['json'], bytes: bytes);
    }
    if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Anonymized research export ready.')));
  }
}
