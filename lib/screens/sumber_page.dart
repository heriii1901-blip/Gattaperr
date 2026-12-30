import 'package:material_ui/material_ui.dart';

import 'kategori_page.dart';
import 'repo_page.dart';
import '../services/sources/manga/hub.dart';
import '../services/sources/manga/site.dart';
import '../services/sources/manga/site_prefs.dart';
import '../theme.dart';

/// Pengaturan → Sumber manga: nyalakan/matikan situs dan ubah domainnya.
class SumberPage extends StatefulWidget {
  const SumberPage({super.key});

  @override
  State<SumberPage> createState() => _SumberPageState();
}

class _SumberPageState extends State<SumberPage> {
  Future<void> _editDomain(MangaSite s) async {
    final c = TextEditingController(text: s.base);
    await showDialog<void>(
      context: context,
      builder: (ctx) {
        final g = GColors.of(ctx);
        return AlertDialog(
          backgroundColor: g.sf,
          title: Text('Domain ${s.name}', style: TextStyle(color: g.tx)),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              TextField(
                controller: c,
                autofocus: true,
                keyboardType: TextInputType.url,
                style: TextStyle(color: g.tx),
                decoration: const InputDecoration(
                  hintText: 'https://contoh.com',
                ),
              ),
              const SizedBox(height: 8),
              Text(
                'Bawaan: ${s.defaultBase}',
                style: TextStyle(color: g.mu, fontSize: 12),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () async {
                await SitePrefs.setBase(s.key, '');
                if (ctx.mounted) Navigator.pop(ctx);
              },
              child: const Text('Reset'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Batal'),
            ),
            TextButton(
              onPressed: () async {
                await SitePrefs.setBase(s.key, c.text);
                if (ctx.mounted) Navigator.pop(ctx);
              },
              child: const Text('Simpan'),
            ),
          ],
        );
      },
    );
    c.dispose();
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final g = GColors.of(context);
    return Scaffold(
      backgroundColor: g.bg,
      appBar: AppBar(
        backgroundColor: g.bg,
        surfaceTintColor: Colors.transparent,
        title: Text(
          'Pengaturan',
          style: TextStyle(color: g.tx, fontWeight: FontWeight.w800),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
        children: [
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: Text('Kategori', style: TextStyle(color: g.tx)),
            trailing: Icon(Icons.chevron_right_rounded, color: g.mu),
            onTap: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const KategoriPage()),
            ),
          ),
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: Text('Repo', style: TextStyle(color: g.tx)),
            trailing: Icon(Icons.chevron_right_rounded, color: g.mu),
            onTap: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const RepoPage()),
            ),
          ),
          const Divider(),
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Text(
              'Matikan situs yang tidak dipakai. Kalau situs pindah domain, '
              'ubah alamatnya di sini tanpa perlu edit kode.',
              style: TextStyle(color: g.mu, fontSize: 13),
            ),
          ),
          for (final s in kMangaSites)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Container(
                padding: const EdgeInsets.fromLTRB(16, 8, 8, 8),
                decoration: BoxDecoration(
                  color: g.sf,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: g.ln),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: InkWell(
                        onTap: () => _editDomain(s),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              s.name,
                              style: TextStyle(
                                color: g.tx,
                                fontSize: 14,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              s.base,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: SitePrefs.isCustom(s.key) ? g.ac : g.mu,
                                fontSize: 12,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: 'Ubah domain',
                      icon: Icon(Icons.edit_rounded, color: g.mu, size: 20),
                      onPressed: () => _editDomain(s),
                    ),
                    Switch(
                      value: SitePrefs.enabled(s.key),
                      onChanged: (v) async {
                        await SitePrefs.setEnabled(s.key, v);
                        if (mounted) setState(() {});
                      },
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}
