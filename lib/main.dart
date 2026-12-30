import 'dart:async';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import 'entry.dart';
import 'entry_store.dart';
import 'mood.dart';

const Color _paper = Color(0xFFF7F2E7);
const Color _ink = Color(0xFF2A2520);
const Color _accent = Color(0xFFA85237);
const Color _hint = Color(0xFF6E6559);
const Color _moodNeutral = Color(0xFFEFE7D8);
const Map<String, Color> _moodColors = {
  'seneng': Color(0xFFFFE8A3),
  'santai': Color(0xFFCDE8D2),
  'capek': Color(0xFFD5E0F2),
  'sedih': Color(0xFFE6D6EE),
};
const List<String> _months = [
  'Jan', 'Feb', 'Mar', 'Apr', 'Mei', 'Jun',
  'Jul', 'Agu', 'Sep', 'Okt', 'Nov', 'Des',
];

String _formatDate(String date) {
  final parts = date.split('-');
  return '${int.parse(parts[2])} ${_months[int.parse(parts[1]) - 1]} ${parts[0]}';
}

String _moodLabel(String mood) =>
    mood.isEmpty ? '' : '${mood[0].toUpperCase()}${mood.substring(1)}';

Color _moodColor(String mood) => _moodColors[mood] ?? _moodNeutral;

void main() => runApp(const DiaryApp());

class DiaryApp extends StatelessWidget {
  const DiaryApp({super.key});

  @override
  Widget build(BuildContext context) {
    final scheme = ColorScheme.fromSeed(
      seedColor: _accent,
      surface: _paper,
      onSurface: _ink,
    );
    return MaterialApp(
      title: 'Diary',
      theme: ThemeData(
        colorScheme: scheme,
        scaffoldBackgroundColor: _paper,
        appBarTheme: const AppBarTheme(
          backgroundColor: _paper,
          foregroundColor: _ink,
          elevation: 0,
        ),
        dividerTheme: DividerThemeData(color: scheme.outlineVariant),
        useMaterial3: true,
      ),
      home: const EntryListScreen(),
    );
  }
}

class EntryListScreen extends StatefulWidget {
  const EntryListScreen({super.key});

  @override
  State<EntryListScreen> createState() => _EntryListScreenState();
}

class _EntryListScreenState extends State<EntryListScreen> {
  EntryStore? _store;
  List<Entry> _entries = [];
  List<String> _corrupted = [];
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = _store == null;
      _error = null;
    });
    try {
      final store = await EntryStore.open();
      final recovered = await _recoverLostPhoto(store);
      final result = await store.readAll();
      if (!mounted) return;
      setState(() {
        _store = store;
        _entries = result.entries;
        _corrupted = result.corrupted;
        _loading = false;
      });
      if (recovered != null) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(recovered)),
        );
      }
      if (result.corrupted.isNotEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('File rusak dilewati: ${result.corrupted.join(', ')}'),
          ),
        );
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = 'Gagal membaca catatan: $e';
      });
    }
  }

  Future<String?> _recoverLostPhoto(EntryStore store) async {
    LostDataResponse response;
    try {
      response = await ImagePicker().retrieveLostData();
    } catch (_) {
      await store.takePendingPhotoDate();
      return null;
    }
    final date = await store.takePendingPhotoDate();
    if (response.isEmpty) return null;
    final file = response.files?.firstOrNull ?? response.file;
    if (response.exception != null || file == null || date == null) {
      return 'Foto sebelumnya gagal dipulihkan.';
    }
    String? newPhoto;
    try {
      final existing = await store.read(date);
      newPhoto = await store.importPhoto(date, file.path);
      final base = existing ?? Entry(date: date, text: '');
      await store.save(
        Entry(
          date: date,
          text: base.text,
          mood: base.mood,
          moodManual: base.moodManual,
          photo: newPhoto,
          favorite: base.favorite,
        ),
      );
      return 'Foto berhasil dipulihkan.';
    } catch (e) {
      if (newPhoto != null) await store.deletePhoto(newPhoto);
      return 'Gagal memulihkan foto: $e';
    }
  }

  Future<void> _openToday() async {
    final store = _store;
    if (store == null) return;
    final date = EntryStore.today();
    final name = '$date.json';
    if (_corrupted.contains(name)) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('File $name rusak dan tidak akan ditimpa.')),
      );
      return;
    }
    final existing = _entries.where((entry) => entry.date == date).firstOrNull;
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => EntryEditorScreen(
          store: store,
          date: date,
          initial: existing,
          model: NaiveBayesMood.train(_entries),
        ),
      ),
    );
    if (mounted) _load();
  }

  Future<void> _openEntry(Entry entry) async {
    final store = _store;
    if (store == null) return;
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => EntryEditorScreen(
          store: store,
          date: entry.date,
          initial: entry,
          model: NaiveBayesMood.train(_entries),
        ),
      ),
    );
    if (mounted) _load();
  }

  Future<void> _export() async {
    final store = _store;
    if (store == null || _entries.isEmpty) return;
    try {
      final temp = await getTemporaryDirectory();
      final file = await store.export(temp);
      await SharePlus.instance.share(
        ShareParams(
          files: [XFile(file.path, mimeType: 'application/zip')],
          subject: 'Diary export ${EntryStore.today()}',
        ),
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Gagal mengekspor: $e')),
        );
      }
    }
  }

  Future<void> _confirmDelete(Entry entry) async {
    final store = _store;
    if (store == null) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Hapus catatan?'),
        content: Text(
          'Catatan ${_formatDate(entry.date)} akan dihapus permanen.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Hapus'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    try {
      await store.delete(entry.date);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Gagal menghapus: $e')),
        );
      }
    }
    if (mounted) _load();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Diary'),
        actions: [
          IconButton(
            icon: const Icon(Icons.share_outlined),
            tooltip: 'Bagikan export',
            onPressed: _entries.isEmpty ? null : _export,
          ),
        ],
      ),
      body: _buildBody(),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _store == null ? null : _openToday,
        icon: const Icon(Icons.edit_outlined),
        label: const Text('Tulis hari ini'),
        tooltip: 'Buka catatan hari ini',
      ),
    );
  }

  Widget _buildBody() {
    if (_loading) {
      return const Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            CircularProgressIndicator(),
            SizedBox(height: 16),
            Text('Memuat catatan...'),
          ],
        ),
      );
    }
    if (_error != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(_error!, textAlign: TextAlign.center),
              const SizedBox(height: 16),
              FilledButton(onPressed: _load, child: const Text('Coba lagi')),
            ],
          ),
        ),
      );
    }
    if (_entries.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'Belum ada catatan',
                style: Theme.of(context).textTheme.headlineSmall,
              ),
              const SizedBox(height: 8),
              const Text(
                'Ketuk "Tulis hari ini" untuk mulai menulis.',
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
      );
    }
    return SafeArea(
      child: ListView.builder(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
        itemCount: _entries.length,
        itemBuilder: (context, index) {
          final entry = _entries[index];
          final moodLabel = _moodLabel(entry.mood);
          final photoFile = _store?.photoFile(entry.photo);
          return Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Card(
              color: _moodColor(entry.mood),
              elevation: 0,
              margin: EdgeInsets.zero,
              clipBehavior: Clip.antiAlias,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(18),
              ),
              child: InkWell(
                onTap: () => _openEntry(entry),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (photoFile != null)
                      Image.file(
                        photoFile,
                        height: 160,
                        fit: BoxFit.cover,
                        cacheWidth: 800,
                        errorBuilder: (context, error, stackTrace) =>
                            const SizedBox.shrink(),
                      ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 12, 4, 14),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Expanded(
                                      child: Text(
                                        _formatDate(entry.date),
                                        style: const TextStyle(
                                          fontSize: 15,
                                          fontWeight: FontWeight.w600,
                                          color: _accent,
                                        ),
                                      ),
                                    ),
                                    if (moodLabel.isNotEmpty)
                                      Padding(
                                        padding:
                                            const EdgeInsets.only(right: 8),
                                        child: Text(
                                          moodLabel,
                                          style: const TextStyle(
                                            fontSize: 13,
                                            fontWeight: FontWeight.w600,
                                            color: _hint,
                                          ),
                                        ),
                                      ),
                                  ],
                                ),
                                const SizedBox(height: 6),
                                Text(
                                  entry.text.trim().isEmpty
                                      ? '(kosong)'
                                      : entry.text,
                                  maxLines: 4,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 20,
                                    height: 1.4,
                                    color: _ink,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          IconButton(
                            icon: const Icon(Icons.delete_outline),
                            tooltip:
                                'Hapus catatan ${_formatDate(entry.date)}',
                            onPressed: () => _confirmDelete(entry),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

class EntryEditorScreen extends StatefulWidget {
  const EntryEditorScreen({
    super.key,
    required this.store,
    required this.date,
    required this.model,
    this.initial,
  });

  final EntryStore store;
  final String date;
  final NaiveBayesMood model;
  final Entry? initial;

  @override
  State<EntryEditorScreen> createState() => _EntryEditorScreenState();
}

class _EntryEditorScreenState extends State<EntryEditorScreen> {
  late final TextEditingController _controller;
  late String _mood;
  late bool _moodManual;
  String? _photo;
  late final bool _favorite;
  Timer? _timer;
  bool _dirty = false;
  bool _canPop = true;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.initial?.text ?? '');
    _mood = widget.initial?.mood ?? '';
    _moodManual = widget.initial?.moodManual == true && _mood.isNotEmpty;
    _photo = widget.initial?.photo;
    _favorite = widget.initial?.favorite ?? false;
  }

  @override
  void dispose() {
    _flush();
    _controller.dispose();
    super.dispose();
  }

  void _onChanged(String text) {
    setState(() {
      _dirty = true;
      _canPop = false;
      _mood = moodFor(
        text: text,
        mood: _mood,
        moodManual: _moodManual,
        model: widget.model,
      );
    });
    _timer?.cancel();
    _timer = Timer(const Duration(milliseconds: 500), _flush);
  }

  void _selectMood(String mood) {
    setState(() {
      _mood = mood;
      _moodManual = true;
      _dirty = true;
      _canPop = false;
    });
    _timer?.cancel();
    _timer = Timer(const Duration(milliseconds: 500), _flush);
  }

  Future<void> _pickPhoto() async {
    await _flush();
    if (!mounted) return;
    try {
      await widget.store.setPendingPhotoDate(widget.date);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Gagal membuka galeri: $e')),
        );
      }
      return;
    }
    XFile? picked;
    try {
      picked = await ImagePicker().pickImage(
        source: ImageSource.gallery,
        maxWidth: 1600,
        maxHeight: 1600,
        imageQuality: 80,
      );
    } catch (e) {
      await widget.store.takePendingPhotoDate();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Gagal memilih foto: $e')),
        );
      }
      return;
    }
    if (picked == null) {
      await widget.store.takePendingPhotoDate();
      return;
    }
    await _applyPhoto(picked.path);
    await widget.store.takePendingPhotoDate();
  }

  Future<void> _applyPhoto(String sourcePath) async {
    String newPhoto;
    try {
      newPhoto = await widget.store.importPhoto(widget.date, sourcePath);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Gagal menyimpan foto: $e')),
        );
      }
      return;
    }
    if (!mounted) {
      await widget.store.deletePhoto(newPhoto);
      return;
    }
    final text = _controller.text;
    try {
      await widget.store.save(
        Entry(
          date: widget.date,
          text: text,
          mood: _mood,
          moodManual: _moodManual && _mood.isNotEmpty,
          photo: newPhoto,
          favorite: _favorite,
        ),
      );
    } catch (e) {
      await widget.store.deletePhoto(newPhoto);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Gagal menyimpan foto: $e')),
        );
      }
      return;
    }
    if (!mounted) return;
    setState(() {
      _photo = newPhoto;
      if (_controller.text == text) {
        _dirty = false;
        _canPop = true;
      }
    });
  }

  Future<void> _removePhoto() async {
    if (_photo == null) return;
    _timer?.cancel();
    final text = _controller.text;
    try {
      if (widget.initial == null && text.trim().isEmpty) {
        await widget.store.delete(widget.date);
      } else {
        await widget.store.save(
          Entry(
            date: widget.date,
            text: text,
            mood: _mood,
            moodManual: _moodManual && _mood.isNotEmpty,
            photo: null,
            favorite: _favorite,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Gagal menghapus foto: $e')),
        );
      }
      return;
    }
    if (!mounted) return;
    setState(() {
      _photo = null;
      if (_controller.text == text) {
        _dirty = false;
        _canPop = true;
      }
    });
  }

  Widget _buildPhotoControls() {
    final photoFile = widget.store.photoFile(_photo);
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (_photo != null) ...[
            ClipRRect(
              borderRadius: BorderRadius.circular(16),
              child: photoFile == null
                  ? Container(
                      height: 120,
                      color: _moodNeutral,
                      alignment: Alignment.center,
                      child: const Text('Foto tidak ditemukan'),
                    )
                  : Image.file(
                      photoFile,
                      height: 160,
                      fit: BoxFit.cover,
                      cacheWidth: 1280,
                      errorBuilder: (context, error, stackTrace) => Container(
                        height: 120,
                        color: _moodNeutral,
                        alignment: Alignment.center,
                        child: const Text('Foto tidak ditemukan'),
                      ),
                    ),
            ),
            const SizedBox(height: 8),
          ],
          Wrap(
            spacing: 8,
            runSpacing: 4,
            children: [
              OutlinedButton.icon(
                onPressed: _pickPhoto,
                icon: const Icon(Icons.photo_library_outlined),
                label: Text(_photo == null ? 'Tambah foto' : 'Ganti foto'),
              ),
              if (_photo != null)
                TextButton.icon(
                  onPressed: _removePhoto,
                  icon: const Icon(Icons.delete_outline),
                  label: const Text('Hapus foto'),
                ),
            ],
          ),
        ],
      ),
    );
  }

  Future<void> _flush() async {
    _timer?.cancel();
    if (!_dirty) return;
    final text = _controller.text;
    if (widget.initial == null && text.trim().isEmpty && _photo == null) {
      if (mounted) {
        setState(() {
          _dirty = false;
          _canPop = true;
        });
      }
      return;
    }
    try {
      await widget.store.save(
        Entry(
          date: widget.date,
          text: text,
          mood: _mood,
          moodManual: _moodManual && _mood.isNotEmpty,
          photo: _photo,
          favorite: _favorite,
        ),
      );
      if (mounted && _controller.text == text) {
        setState(() {
          _dirty = false;
          _canPop = true;
        });
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Gagal menyimpan: $e'),
            action: SnackBarAction(label: 'Coba lagi', onPressed: _flush),
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return PopScope<bool>(
      canPop: _canPop,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        await _flush();
        if (mounted && _canPop) {
          Navigator.of(context).pop();
        }
      },
      child: Scaffold(
        appBar: AppBar(title: Text(_formatDate(widget.date))),
        body: SafeArea(
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 8),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Wrap(
                    spacing: 8,
                    runSpacing: 4,
                    children: [
                      for (final mood in moodValues)
                        ChoiceChip(
                          label: Text(_moodLabel(mood)),
                          selected: _mood == mood,
                          onSelected: (_) => _selectMood(mood),
                        ),
                    ],
                  ),
                ),
              ),
              _buildPhotoControls(),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  child: TextField(
                    controller: _controller,
                    onChanged: _onChanged,
                    maxLines: null,
                    expands: true,
                    textAlignVertical: TextAlignVertical.top,
                    style: const TextStyle(
                      fontSize: 20,
                      height: 1.6,
                      color: _ink,
                    ),
                    decoration: const InputDecoration(
                      hintText: 'Tulis hari ini...',
                      border: InputBorder.none,
                      hintStyle: TextStyle(color: _hint),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
