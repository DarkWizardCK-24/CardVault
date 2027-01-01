import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:cardvault/core/core.dart';
import 'package:cardvault/ui/screens/screens.dart';
import 'package:cardvault/ui/widgets/widgets.dart';

String _pdfTextIsolate((Uint8List, String?) a) => StatementImporter.pdfText(a.$1, password: a.$2);

/// Import transactions from a bank CSV or PDF statement — parsed on this device, reviewed before saving.
class ImportScreen extends ConsumerStatefulWidget {
  final String? cardId;

  /// Pre-loads a CSV (file name, contents) — used by the screenshot journey to show the review step.
  final (String, String)? preview;
  const ImportScreen({super.key, this.cardId, this.preview});
  @override
  ConsumerState<ImportScreen> createState() => _ImportState();
}

class _ImportState extends ConsumerState<ImportScreen> {
  String? cardId;
  String? fileName;
  bool busy = false, markPaid = false, isPdf = false;
  List<List<String>> csv = const [];
  int header = -1;
  List<ColRole> roles = const [];
  List<ImportRow> rows = const [];
  int dupes = 0;

  @override
  void initState() {
    super.initState();
    final cards = ref.read(dataProvider).liveCards.toList();
    cardId = widget.cardId ?? (cards.isEmpty ? null : cards.first.id);
    final p = widget.preview;
    if (p != null) {
      fileName = p.$1;
      WidgetsBinding.instance.addPostFrameCallback((_) => _loadCsv(p.$2));
    }
  }

  Future<void> pick() async {
    final f = await FilePicker.pickFile(dialogTitle: 'Choose a statement (CSV or PDF)', type: FileType.custom, allowedExtensions: const ['csv', 'pdf', 'txt']);
    if (f == null) return;
    final bytes = await f.readAsBytes();
    setState(() {
      busy = true;
      fileName = f.name;
      isPdf = f.name.toLowerCase().endsWith('.pdf');
    });
    try {
      if (isPdf) {
        await _loadPdf(bytes);
      } else {
        _loadCsv(StatementImporter.decodeBytes(bytes));
      }
    } catch (e) {
      if (mounted) toast(context, 'Could not read this file');
      setState(() => rows = const []);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> _loadPdf(Uint8List bytes) async {
    String? pw;
    var wrong = false;
    while (true) {
      try {
        final text = await compute(_pdfTextIsolate, (bytes, pw));
        _setRows(StatementImporter.parseStatementText(text));
        if (rows.isEmpty && mounted) toast(context, 'No transactions found — try the CSV export from your bank');
        return;
      } on StatementPasswordRequired {
        if (!mounted) return;
        pw = await askBackupPassword(context, wrong ? 'Wrong password — try again' : 'Statement password',
            message: 'This PDF is password-protected. Banks usually use part of your name and date of birth — check the statement email. The password is used once and not stored.');
        if (pw == null) {
          setState(() => fileName = null);
          return;
        }
        wrong = true;
      }
    }
  }

  void _loadCsv(String text) {
    csv = StatementImporter.parseCsv(text);
    header = StatementImporter.findHeader(csv);
    final width = csv.isEmpty ? 0 : csv.map((r) => r.length).reduce((a, b) => a > b ? a : b);
    roles = header >= 0 ? StatementImporter.guessColumns(csv[header]) : List.filled(width, ColRole.ignore);
    if (roles.length < width) roles = [...roles, ...List.filled(width - roles.length, ColRole.ignore)];
    _remap();
  }

  void _remap() => _setRows(StatementImporter.mapRows(csv, roles, headerIndex: header));

  void _setRows(List<ImportRow> r) {
    final existing = ref.read(dataProvider).txns;
    dupes = StatementImporter.markDuplicates(r, existing, cardId: cardId);
    setState(() => rows = r);
  }

  Future<void> save() async {
    final sel = rows.where((r) => r.selected).toList();
    if (sel.isEmpty || cardId == null) return;
    final card = ref.read(dataProvider).card(cardId!);
    await ref.read(dataProvider.notifier).importTxns(
      [for (final r in sel) r.toTxn(cardId!)..paid = markPaid],
      source: card == null ? 'a statement' : '${card.title} statement',
    );
    if (!mounted) return;
    HapticFeedback.mediumImpact();
    Navigator.pop(context);
    toast(context, 'Imported ${sel.length} transaction${sel.length == 1 ? '' : 's'}');
  }

  Future<void> _pickCategory(ImportRow r) async {
    final c = await sheet<String>(context, SafeArea(
      child: SingleChildScrollView(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          for (final k in kTxnCats)
            ListTile(leading: Icon(catIcon(k), color: C.gold), title: Text(k), trailing: r.category == k ? const Icon(Icons.check_rounded, color: C.gold) : null, onTap: () => Navigator.pop(context, k)),
        ]),
      ),
    ));
    if (c == null) return;
    // apply to every selected row with the same merchant, which is usually what you want
    setState(() {
      for (final x in rows) {
        if (x == r || x.merchant == r.merchant) x.category = c;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final d = ref.watch(dataProvider);
    final cards = d.liveCards.toList();
    final sel = rows.where((r) => r.selected).toList();
    final total = sel.fold(0.0, (a, r) => a + (r.isCredit ? -r.amount : r.amount));

    return Screen(
      title: 'Import statement',
      subtitle: 'CSV or PDF · read on this device',
      children: [
        if (cards.isEmpty)
          const EmptyState(icon: Icons.credit_card_off_outlined, title: 'Add a card first', message: 'Imported transactions are linked to one of your cards.')
        else ...[
          _Step(1, 'Card', child: DropdownButtonFormField<String>(
            initialValue: cardId,
            isExpanded: true,
            dropdownColor: C.charcoal,
            borderRadius: BorderRadius.circular(16),
            decoration: const InputDecoration(labelText: 'Import into', prefixIcon: Icon(Icons.credit_card_rounded, size: 18)),
            items: [for (final c in cards) DropdownMenuItem(value: c.id, child: Text('${c.title} ••${c.last4}', overflow: TextOverflow.ellipsis))],
            onChanged: (v) {
              cardId = v;
              if (rows.isNotEmpty) _setRows(rows);
            },
          )).rise(),
          _Step(2, 'Statement file', child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            if (fileName != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Row(children: [
                  Icon(isPdf ? Icons.picture_as_pdf_rounded : Icons.table_chart_rounded, color: C.gold, size: 20),
                  const SizedBox(width: 10),
                  Expanded(child: Text(fileName!, style: T.body, overflow: TextOverflow.ellipsis)),
                  if (rows.isNotEmpty) Tag('${rows.length} rows', color: C.teal),
                ]),
              ),
            GoldButton(fileName == null ? 'Choose CSV or PDF' : 'Choose another file', icon: Icons.upload_file_rounded, outline: fileName != null, busy: busy, onTap: pick),
            const SizedBox(height: 10),
            Text('Works with CSV downloads from HDFC, ICICI, SBI, Axis, Kotak, Bank of India and most others, and with PDF e-statements (password-protected ones too). Nothing is uploaded.', style: T.caption),
          ])).rise(1),
          if (!isPdf && csv.isNotEmpty) _ColumnsCard(
            csv: csv,
            header: header,
            roles: roles,
            onChanged: (i, r) {
              setState(() {
                final next = [...roles];
                // a role other than "ignore" may only be on one column
                if (r != ColRole.ignore) {
                  for (var k = 0; k < next.length; k++) {
                    if (next[k] == r) next[k] = ColRole.ignore;
                  }
                }
                next[i] = r;
                roles = next;
              });
              _remap();
            },
            onHeader: (h) {
              setState(() => header = h);
              _remap();
            },
          ).rise(2),
          if (rows.isNotEmpty) ...[
            SectionHeader('Review · ${sel.length} of ${rows.length} selected', trailing: TextButton(
              onPressed: () => setState(() {
                final all = sel.length != rows.length;
                for (final r in rows) {
                  r.selected = all;
                }
              }),
              child: Text(sel.length == rows.length ? 'Select none' : 'Select all'),
            )),
            if (dupes > 0)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Glass(
                  tint: [C.warn.withValues(alpha: .14), C.warn.withValues(alpha: .03)],
                  padding: const EdgeInsets.all(12),
                  child: Row(children: [
                    const Icon(Icons.content_copy_rounded, color: C.warn, size: 18),
                    const SizedBox(width: 10),
                    Expanded(child: Text('$dupes row${dupes == 1 ? ' looks' : 's look'} already recorded (same day, amount and merchant) and ${dupes == 1 ? 'is' : 'are'} skipped. Tick to import anyway.', style: T.caption.copyWith(color: C.text))),
                  ]),
                ),
              ),
            Glass(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
              child: Column(children: [
                for (final (i, r) in rows.take(400).indexed) ...[
                  if (i > 0) const Divider(height: 1),
                  _RowTile(r, onToggle: (v) => setState(() => r.selected = v), onCategory: () => _pickCategory(r)),
                ],
              ]),
            ),
            if (rows.length > 400) Padding(padding: const EdgeInsets.only(top: 8), child: Text('Showing the first 400 rows; all ${rows.length} are imported if selected.', style: T.caption)),
            const SizedBox(height: 12),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: Text('Mark imported spends as paid', style: T.body),
              subtitle: Text('Use for past statements you have already settled', style: T.caption),
              value: markPaid,
              onChanged: (v) => setState(() => markPaid = v),
            ),
            const SizedBox(height: 8),
            GoldButton(sel.isEmpty ? 'Nothing selected' : 'Import ${sel.length} · ${money(total)}', icon: Icons.download_done_rounded, onTap: sel.isEmpty ? null : save),
          ] else if (fileName != null && !busy)
            const Padding(
              padding: EdgeInsets.only(top: 8),
              child: EmptyState(icon: Icons.search_off_rounded, title: 'No transactions recognised', message: 'For CSV files, set which column holds the date and the amount above. For PDFs, try your bank’s CSV / Excel download instead.'),
            ),
        ],
      ],
    );
  }
}

class _Step extends StatelessWidget {
  final int n;
  final String title;
  final Widget child;
  const _Step(this.n, this.title, {required this.child});
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: Glass(
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(children: [
              Container(
                width: 26, height: 26, alignment: Alignment.center,
                decoration: const BoxDecoration(shape: BoxShape.circle, gradient: C.goldGradient),
                child: Text('$n', style: T.h3.copyWith(color: C.obsidian, fontSize: 12.5)),
              ),
              const SizedBox(width: 10),
              Text(title, style: T.h3),
            ]),
            const SizedBox(height: 12),
            child,
          ]),
        ),
      );
}

/// Column mapping for CSV files: role per column with a sample value.
class _ColumnsCard extends StatelessWidget {
  final List<List<String>> csv;
  final int header;
  final List<ColRole> roles;
  final void Function(int col, ColRole role) onChanged;
  final void Function(int header) onHeader;
  const _ColumnsCard({required this.csv, required this.header, required this.roles, required this.onChanged, required this.onHeader});

  @override
  Widget build(BuildContext context) {
    final head = header >= 0 && header < csv.length ? csv[header] : const <String>[];
    final sample = csv.length > header + 1 ? csv[header + 1] : const <String>[];
    final ok = roles.contains(ColRole.date) && (roles.contains(ColRole.amount) || roles.contains(ColRole.debit) || roles.contains(ColRole.credit));
    return _Step(3, 'Columns', child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(children: [
        Icon(ok ? Icons.auto_awesome_rounded : Icons.tune_rounded, size: 16, color: ok ? C.teal : C.warn),
        const SizedBox(width: 8),
        Expanded(child: Text(ok ? 'Detected automatically — adjust if anything looks off.' : 'Pick the date and amount columns.', style: T.caption.copyWith(color: ok ? C.teal : C.warn))),
      ]),
      const SizedBox(height: 10),
      Row(children: [
        Text('Header row', style: T.caption),
        const Spacer(),
        IconButton(visualDensity: VisualDensity.compact, icon: const Icon(Icons.remove_rounded, size: 18), onPressed: header > -1 ? () => onHeader(header - 1) : null),
        Text(header < 0 ? 'none' : '${header + 1}', style: T.h3),
        IconButton(visualDensity: VisualDensity.compact, icon: const Icon(Icons.add_rounded, size: 18), onPressed: header < csv.length - 2 ? () => onHeader(header + 1) : null),
      ]),
      for (var i = 0; i < roles.length; i++)
        Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Row(children: [
            Expanded(
              flex: 6,
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(i < head.length && head[i].isNotEmpty ? head[i] : 'Column ${i + 1}', style: T.body, maxLines: 1, overflow: TextOverflow.ellipsis),
                if (i < sample.length) Text(sample[i], style: T.caption, maxLines: 1, overflow: TextOverflow.ellipsis),
              ]),
            ),
            const SizedBox(width: 10),
            Expanded(
              flex: 5,
              child: DropdownButtonFormField<ColRole>(
                key: ValueKey('col$i${roles[i]}'),
                initialValue: roles[i],
                isDense: true,
                isExpanded: true,
                dropdownColor: C.charcoal,
                borderRadius: BorderRadius.circular(14),
                decoration: const InputDecoration(isDense: true, contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 10)),
                items: [for (final r in ColRole.values) DropdownMenuItem(value: r, child: Text(r.label, overflow: TextOverflow.ellipsis, style: T.caption.copyWith(color: r == ColRole.ignore ? C.muted : C.text)))],
                onChanged: (r) => onChanged(i, r ?? ColRole.ignore),
              ),
            ),
          ]),
        ),
    ]));
  }
}

class _RowTile extends StatelessWidget {
  final ImportRow r;
  final ValueChanged<bool> onToggle;
  final VoidCallback onCategory;
  const _RowTile(this.r, {required this.onToggle, required this.onCategory});
  @override
  Widget build(BuildContext context) => InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: () => onToggle(!r.selected),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 4),
          child: Row(children: [
            Checkbox(value: r.selected, onChanged: (v) => onToggle(v ?? false), activeColor: C.gold, checkColor: C.obsidian),
            Expanded(
              child: Opacity(
                opacity: r.selected ? 1 : .55,
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(r.merchant, style: T.h3.copyWith(fontSize: 14), maxLines: 1, overflow: TextOverflow.ellipsis),
                  const SizedBox(height: 3),
                  Wrap(spacing: 6, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
                    Text(dShort(r.date), style: T.caption),
                    GestureDetector(
                      onTap: onCategory,
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                        decoration: BoxDecoration(borderRadius: BorderRadius.circular(10), border: Border.all(color: C.gold.withValues(alpha: .45))),
                        child: Row(mainAxisSize: MainAxisSize.min, children: [
                          Icon(catIcon(r.category), size: 12, color: C.gold),
                          const SizedBox(width: 4),
                          Text(r.category, style: T.caption.copyWith(color: C.gold, fontSize: 11)),
                        ]),
                      ),
                    ),
                    if (r.duplicate) const Tag('Duplicate', color: C.warn),
                    if (r.isCredit) const Tag('Credit', color: C.teal),
                  ]),
                ]),
              ),
            ),
            const SizedBox(width: 8),
            Text('${r.isCredit ? '+' : ''}${money(r.amount, decimals: r.amount != r.amount.roundToDouble())}',
                style: T.num(14, c: r.isCredit ? C.teal : C.text)),
          ]),
        ),
      );
}
