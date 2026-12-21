import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../services/auto_backup.dart';
import '../services/backup_file.dart';
import '../state/app_store.dart';
import '../theme.dart';
import '../widgets/common.dart';
import 'sumber_page.dart';

/// Menu Profil: foto + nama (bisa diedit), tema, backup & restore.
class ProfilPage extends StatelessWidget {
  final AppStore store;
  const ProfilPage({super.key, required this.store});

  void _soon(BuildContext context) =>
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Belum tersedia, diisi di tahap berikutnya')),
      );

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: store,
    builder: (context, _) {
      final g = GColors.of(context);
      return ListView(
        padding: const EdgeInsets.fromLTRB(20, 10, 20, kNavSpace),
        children: [
          Center(
            child: GestureDetector(
              onTap: () => _editProfile(context),
              child: _Avatar(pic: store.profilePic, size: 96),
            ),
          ),
          const SizedBox(height: 12),
          Center(
            child: Text(
              store.profileName,
              style: TextStyle(
                color: g.tx,
                fontSize: 22,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
          const SizedBox(height: 4),
          Center(
            child: TextButton.icon(
              onPressed: () => _editProfile(context),
              icon: const Icon(Icons.edit_rounded, size: 18),
              label: const Text('Edit profil'),
            ),
          ),
          const SizedBox(height: 14),
          _Menu(
            'Pengaturan',
            onTap: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const SumberPage()),
            ),
          ),
          _Menu('Tampilan', onTap: () => _tampilan(context)),
          _Menu('Backup & Restore', onTap: () => _backupSheet(context)),
          _Menu('Tentang', onTap: () => _soon(context)),
        ],
      );
    },
  );

  // ---------- tampilan: layar ngambang berisi tema + kolom per baris ----------
  Future<void> _tampilan(BuildContext context) => showDialog<void>(
    context: context,
    builder: (ctx) => Dialog(
      backgroundColor: GColors.of(ctx).sf,
      insetPadding: const EdgeInsets.symmetric(horizontal: 28, vertical: 24),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 380), // bentuk berdiri
        child: ListenableBuilder(
          listenable: store,
          builder: (ctx, _) => _TampilanBody(
            store: store,
            onClose: () => Navigator.pop(ctx),
          ),
        ),
      ),
    ),
  );

  // ---------- edit profil ----------
  Future<void> _editProfile(BuildContext context) async {
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (_) => _EditSheet(store: store),
    );
  }

  // ---------- backup & restore ----------
  Future<void> _backupSheet(BuildContext context) async {
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (sheet) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Backup & Restore',
                style: Theme.of(context).textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                'Isi backup: nama, foto profil, Koleksi, progres tonton dan baca, serta pengaturan.',
                style: TextStyle(color: GColors.of(context).mu, fontSize: 13),
              ),
              const SizedBox(height: 14),
              if (BackupFile.supported) ...[
                _Menu(
                  'Buat file backup otomatis',
                  onTap: () {
                    Navigator.pop(sheet);
                    _createBackupFile(context);
                  },
                ),
                _Menu(
                  'Pulihkan & sambungkan file backup',
                  onTap: () {
                    Navigator.pop(sheet);
                    _doRestore(context, link: true);
                  },
                ),
              ],
              _Menu(
                'Buat backup',
                onTap: () {
                  Navigator.pop(sheet);
                  _doBackup(context);
                },
              ),
              _Menu(
                'Pulihkan dari backup',
                onTap: () {
                  Navigator.pop(sheet);
                  _doRestore(context);
                },
              ),
              _Menu(
                'Pulihkan dari backup otomatis',
                onTap: () {
                  Navigator.pop(sheet);
                  _doRestore(context, auto: true);
                },
              ),
              const SizedBox(height: 10),
              Text(
                'Backup otomatis jalan sendiri tiap app ditutup (2 versi terakhir). Lokasi:',
                style: TextStyle(color: GColors.of(context).mu, fontSize: 12),
              ),
              FutureBuilder<String>(
                future: AutoBackup.folder(),
                builder: (_, s) => Text(
                  s.data ?? '',
                  style: TextStyle(color: GColors.of(context).mu, fontSize: 11),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _doBackup(BuildContext context) async {
    final msg = ScaffoldMessenger.of(context);
    try {
      final t = DateTime.now();
      String two(int x) => x.toString().padLeft(2, '0');
      final name =
          'gattaper_backup_${t.year}-${two(t.month)}-${two(t.day)}_${two(t.hour)}${two(t.minute)}.json';
      final bytes = Uint8List.fromList(
        utf8.encode(jsonEncode(store.exportBackup())),
      );
      // dialog simpan bawaan Android: pilih sendiri foldernya di penyimpanan internal
      final out = await FilePicker.saveFile(
        dialogTitle: 'Simpan backup Gattaper',
        fileName: name,
        bytes: bytes,
      );
      if (out == null) return; // dibatalkan
      msg.showSnackBar(const SnackBar(content: Text('Backup disimpan')));
    } catch (e) {
      msg.showSnackBar(SnackBar(content: Text('Backup gagal: $e')));
    }
  }

  Future<void> _createBackupFile(BuildContext context) async {
    final msg = ScaffoldMessenger.of(context);
    try {
      final uri = await BackupFile.create();
      if (uri == null) return;
      await BackupFile.write(uri, store.exportBackup());
      await BackupFile.use(uri);
      msg.showSnackBar(
        const SnackBar(content: Text('File backup tersambung')),
      );
    } catch (e) {
      msg.showSnackBar(SnackBar(content: Text('Backup gagal: $e')));
    }
  }

  Future<void> _doRestore(
    BuildContext context, {
    bool auto = false,
    bool link = false,
  }) async {
    final msg = ScaffoldMessenger.of(context);
    try {
      dynamic j;
      String? uri;
      if (auto) {
        j = await AutoBackup.read();
        if (j == null) {
          msg.showSnackBar(
            const SnackBar(content: Text('Belum ada backup otomatis')),
          );
          return;
        }
      } else if (link) {
        uri = await BackupFile.pick();
        if (uri == null) return;
        j = jsonDecode(await BackupFile.read(uri));
      } else {
        final f = await FilePicker.pickFile();
        if (f == null) return; // dibatalkan
        j = jsonDecode(utf8.decode(await f.readAsBytes()));
      }
      if (j is! Map<String, dynamic> || j['app'] != 'gattaper') {
        msg.showSnackBar(
          const SnackBar(content: Text('Itu bukan file backup Gattaper')),
        );
        return;
      }
      if (!context.mounted) return;
      final n = (j['koleksi'] as List?)?.length ?? 0;
      final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Pulihkan backup?'),
          content: Text(
            'Koleksi ($n judul), riwayat, nama, dan foto profil sekarang akan diganti dengan isi backup.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Batal'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Pulihkan'),
            ),
          ],
        ),
      );
      if (ok != true) return;
      await store.importBackup(j);
      if (uri != null) await BackupFile.use(uri);
      msg.showSnackBar(
        const SnackBar(content: Text('Backup berhasil dipulihkan')),
      );
    } catch (e) {
      msg.showSnackBar(SnackBar(content: Text('Restore gagal: $e')));
    }
  }
}

/// Foto profil bulat; kalau belum ada foto, ikon orang netral.
class _Avatar extends StatelessWidget {
  final Uint8List? pic;
  final double size;
  const _Avatar({required this.pic, required this.size});

  @override
  Widget build(BuildContext context) {
    final g = GColors.of(context);
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: g.sf2,
        border: Border.all(color: g.ln),
        image: pic == null
            ? null
            : DecorationImage(image: MemoryImage(pic!), fit: BoxFit.cover),
      ),
      child: pic == null
          ? Icon(Icons.person_rounded, size: size * .55, color: g.mu)
          : null,
    );
  }
}

/// Lembar edit: ganti foto (dikecilkan otomatis), hapus foto, ganti nama.
class _EditSheet extends StatefulWidget {
  final AppStore store;
  const _EditSheet({required this.store});

  @override
  State<_EditSheet> createState() => _EditSheetState();
}

class _EditSheetState extends State<_EditSheet> {
  late final _name = TextEditingController(text: widget.store.profileName);
  late Uint8List? _pic = widget.store.profilePic;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _pickPhoto() async {
    final msg = ScaffoldMessenger.of(context);
    try {
      final f = await FilePicker.pickFile(type: FileType.image);
      if (f == null) return;
      final raw = await f.readAsBytes();
      final codec = await ui.instantiateImageCodec(raw, targetWidth: 320);
      final frame = await codec.getNextFrame();
      final png = await frame.image.toByteData(format: ui.ImageByteFormat.png);
      if (png == null || !mounted) return;
      setState(() => _pic = png.buffer.asUint8List());
    } catch (e) {
      msg.showSnackBar(SnackBar(content: Text('Gagal memuat foto: $e')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final g = GColors.of(context);
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              GestureDetector(
                onTap: _pickPhoto,
                child: _Avatar(pic: _pic, size: 96),
              ),
              const SizedBox(height: 8),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  TextButton(onPressed: _pickPhoto, child: const Text('Ganti foto')),
                  if (_pic != null)
                    TextButton(
                      onPressed: () => setState(() => _pic = null),
                      child: const Text('Hapus foto'),
                    ),
                ],
              ),
              const SizedBox(height: 8),
              TextField(
                controller: _name,
                maxLength: 24,
                textInputAction: TextInputAction.done,
                decoration: InputDecoration(
                  labelText: 'Nama',
                  filled: true,
                  fillColor: g.sf,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(16),
                    borderSide: BorderSide(color: g.ln),
                  ),
                ),
              ),
              const SizedBox(height: 8),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed: () {
                    widget.store.setProfile(_name.text, _pic);
                    Navigator.pop(context);
                  },
                  child: const Text('Simpan'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Menu extends StatelessWidget {
  final String label;
  final VoidCallback onTap;
  const _Menu(this.label, {required this.onTap});

  @override
  Widget build(BuildContext context) {
    final g = GColors.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Material(
        color: g.sf,
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: g.ln),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    label,
                    style: TextStyle(
                      color: g.tx,
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                Icon(Icons.chevron_right_rounded, color: g.mu),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Isi layar "Tampilan": pilihan tema + slider kolom per baris (Koleksi dan Cari).
class _TampilanBody extends StatelessWidget {
  final AppStore store;
  final VoidCallback onClose;
  const _TampilanBody({required this.store, required this.onClose});

  Widget _label(GColors g, String t, [String? right]) => Padding(
    padding: const EdgeInsets.only(top: 18, bottom: 6),
    child: Row(
      children: [
        Expanded(
          child: Text(
            t,
            style: TextStyle(
              color: g.mu,
              fontSize: 13,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
        if (right != null)
          Text(
            right,
            style: TextStyle(
              color: g.ac,
              fontSize: 13,
              fontWeight: FontWeight.w800,
            ),
          ),
      ],
    ),
  );

  // garis progress ala Tachiyomi: geser untuk pilih 2 sampai 5 kolom
  Widget _cols(GColors g, String title, int cols, void Function(int) onSet) =>
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _label(g, title, cols == 0 ? 'Otomatis' : '$cols'),
          Slider(
            min: 2,
            max: 5,
            divisions: 3,
            value: (cols == 0 ? 3 : cols.clamp(2, 5)).toDouble(),
            onChanged: (v) {
              if (v.round() != cols) onSet(v.round());
            },
          ),
        ],
      );

  @override
  Widget build(BuildContext context) {
    final g = GColors.of(context);
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 22, 20, 12),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Tampilan',
            style: Theme.of(context).textTheme.titleLarge?.copyWith(
              fontWeight: FontWeight.w800,
            ),
          ),
          _label(g, 'Tema'),
          SizedBox(
            width: double.infinity,
            child: SegmentedButton<ThemeMode>(
              showSelectedIcon: false,
              segments: const [
                ButtonSegment(value: ThemeMode.system, label: Text('Sistem')),
                ButtonSegment(value: ThemeMode.light, label: Text('Terang')),
                ButtonSegment(value: ThemeMode.dark, label: Text('Gelap')),
              ],
              selected: {store.themeMode},
              onSelectionChanged: (s) => store.setThemeMode(s.first),
            ),
          ),
          _cols(
            g,
            'Kolom per baris: Koleksi',
            store.gridKoleksi,
            (n) => store.setGridCols('koleksi', n),
          ),
          _cols(
            g,
            'Kolom per baris: Cari',
            store.gridCari,
            (n) => store.setGridCols('cari', n),
          ),
          Align(
            alignment: Alignment.centerRight,
            child: TextButton(onPressed: onClose, child: const Text('Tutup')),
          ),
        ],
      ),
    );
  }
}
