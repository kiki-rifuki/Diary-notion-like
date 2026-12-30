import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import 'entry.dart';
import 'entry_store.dart';
import 'mood.dart';
import 'recap.dart';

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
const List<String> _monthNames = [
  'Januari', 'Februari', 'Maret', 'April', 'Mei', 'Juni',
  'Juli', 'Agustus', 'September', 'Oktober', 'November', 'Desember',
];

bool _reduceMotion(BuildContext context) =>
    MediaQuery.maybeOf(context)?.disableAnimations ?? false;

Widget _heroPhoto(
  BuildContext context, {
  required String tag,
  required Widget child,
  bool enabled = true,
}) {
  if (!enabled || _reduceMotion(context)) return child;
  return Hero(tag: tag, child: child);
}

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

  Future<void> _openRecap() async {
    final store = _store;
    if (store == null) return;
    final recap = buildRecap(_entries, recapYearFor(DateTime.now()));
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => RecapStoryScreen(store: store, recap: recap),
      ),
    );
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
          TextButton.icon(
            onPressed: _store == null ? null : _openRecap,
            icon: const Icon(Icons.auto_stories_outlined),
            label: const Text('Rekap'),
          ),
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
                      _heroPhoto(
                        context,
                        tag: 'photo-${entry.date}-${entry.photo}',
                        child: Image.file(
                          photoFile,
                          height: 160,
                          fit: BoxFit.cover,
                          cacheWidth: 800,
                          errorBuilder: (context, error, stackTrace) =>
                              const SizedBox.shrink(),
                        ),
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
  late bool _favorite;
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

  void _toggleFavorite() {
    setState(() {
      _favorite = !_favorite;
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
                  : _heroPhoto(
                      context,
                      tag: 'photo-${widget.date}-$_photo',
                      enabled: widget.initial?.photo == _photo,
                      child: Image.file(
                        photoFile,
                        height: 160,
                        fit: BoxFit.cover,
                        cacheWidth: 1280,
                        errorBuilder: (context, error, stackTrace) =>
                            Container(
                          height: 120,
                          color: _moodNeutral,
                          alignment: Alignment.center,
                          child: const Text('Foto tidak ditemukan'),
                        ),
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
        appBar: AppBar(
          title: Text(_formatDate(widget.date)),
          actions: [
            IconButton(
              icon: Icon(_favorite ? Icons.star : Icons.star_border),
              tooltip: _favorite ? 'Hapus dari favorit' : 'Tandai favorit',
              color: _favorite ? _accent : null,
              onPressed: _toggleFavorite,
            ),
          ],
        ),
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

Future<void> _setSystemUiMode(SystemUiMode mode) async {
  try {
    await SystemChrome.setEnabledSystemUIMode(mode);
  } catch (_) {
    // System UI mode is best effort.
  }
}

class _RecapSlide {
  const _RecapSlide({
    required this.color,
    required this.foreground,
    required this.child,
  });

  final Color color;
  final Color foreground;
  final Widget child;
}

class RecapStoryScreen extends StatefulWidget {
  const RecapStoryScreen({
    super.key,
    required this.store,
    required this.recap,
  });

  final EntryStore store;
  final Recap recap;

  @override
  State<RecapStoryScreen> createState() => _RecapStoryScreenState();
}

class _RecapStoryScreenState extends State<RecapStoryScreen> {
  final PageController _controller = PageController();
  int _page = 0;

  @override
  void initState() {
    super.initState();
    unawaited(_setSystemUiMode(SystemUiMode.immersiveSticky));
  }

  @override
  void dispose() {
    _controller.dispose();
    unawaited(_setSystemUiMode(SystemUiMode.edgeToEdge));
    super.dispose();
  }

  int get _slideCount => widget.recap.isEmpty ? 1 : 7;

  void _next(bool reduceMotion) {
    if (_page >= _slideCount - 1) return;
    final target = _page + 1;
    if (reduceMotion) {
      _controller.jumpToPage(target);
      setState(() => _page = target);
    } else {
      unawaited(
        _controller.nextPage(
          duration: const Duration(milliseconds: 320),
          curve: Curves.easeOutCubic,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final reduceMotion = _reduceMotion(context);
    final slides = _slides(widget.recap, reduceMotion);
    final overlayColor = slides[_page.clamp(0, slides.length - 1)].foreground;

    return Scaffold(
      backgroundColor: slides.first.color,
      body: Stack(
        children: [
          PageView.builder(
            controller: _controller,
            itemCount: slides.length,
            onPageChanged: (index) => setState(() => _page = index),
            itemBuilder: (context, index) {
              final slide = slides[index];
              return GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => _next(reduceMotion),
                child: ColoredBox(
                  color: slide.color,
                  child: SafeArea(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(24, 64, 24, 32),
                      child: TweenAnimationBuilder<double>(
                        tween: Tween(begin: 0, end: 1),
                        duration: reduceMotion
                            ? Duration.zero
                            : const Duration(milliseconds: 360),
                        curve: Curves.easeOutCubic,
                        builder: (context, value, child) => Opacity(
                          opacity: value,
                          child: Transform.translate(
                            offset: Offset(0, 18 * (1 - value)),
                            child: child,
                          ),
                        ),
                        child: slide.child,
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 4, 0),
                child: Row(
                  children: [
                    Expanded(
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(4),
                        child: LinearProgressIndicator(
                          value: (_page + 1) / slides.length,
                          minHeight: 4,
                          backgroundColor: overlayColor.withAlpha(64),
                          valueColor:
                              AlwaysStoppedAnimation<Color>(overlayColor),
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: 'Tutup rekap',
                      icon: const Icon(Icons.close),
                      color: overlayColor,
                      onPressed: () => Navigator.of(context).maybePop(),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  List<_RecapSlide> _slides(Recap recap, bool reduceMotion) {
    const light = Color(0xFFFBF5EB);
    const dark = _ink;
    if (recap.isEmpty) {
      return [
        _RecapSlide(
          color: const Color(0xFF5B4A3F),
          foreground: light,
          child: Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.auto_stories_outlined,
                    color: light, size: 56),
                const SizedBox(height: 20),
                Text(
                  'Belum ada catatan di ${recap.year}',
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: light,
                    fontSize: 24,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
        ),
      ];
    }

    return [
      _RecapSlide(
        color: _accent,
        foreground: light,
        child: _cover(recap, light, reduceMotion),
      ),
      _RecapSlide(
        color: const Color(0xFF2E5A4C),
        foreground: light,
        child: _busiestMonth(recap, light, reduceMotion),
      ),
      _RecapSlide(
        color: const Color(0xFF3C4C7C),
        foreground: light,
        child: _streak(recap, light, reduceMotion),
      ),
      _RecapSlide(
        color: recap.topMood == null ? _moodNeutral : _moodColor(recap.topMood!),
        foreground: dark,
        child: _mood(recap, dark, reduceMotion),
      ),
      _RecapSlide(
        color: const Color(0xFF5A4632),
        foreground: light,
        child: _word(recap, light, reduceMotion),
      ),
      _RecapSlide(
        color: _ink,
        foreground: light,
        child: _favoritePhoto(recap, light),
      ),
      _RecapSlide(
        color: const Color(0xFFEDE1C8),
        foreground: dark,
        child: _poster(recap, dark),
      ),
    ];
  }

  Widget _count(int value, Color color, bool reduceMotion, double fontSize) {
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: value.toDouble()),
      duration:
          reduceMotion ? Duration.zero : const Duration(milliseconds: 850),
      curve: Curves.easeOutCubic,
      builder: (context, current, _) => Text(
        '${current.round()}',
        style: TextStyle(
          color: color,
          fontSize: fontSize,
          fontWeight: FontWeight.w700,
          height: 1.05,
        ),
      ),
    );
  }

  Widget _cover(Recap recap, Color fg, bool reduceMotion) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            'Rekap ${recap.year}',
            textAlign: TextAlign.center,
            style: TextStyle(
              color: fg,
              fontSize: 28,
              fontWeight: FontWeight.w600,
              letterSpacing: 0.5,
            ),
          ),
          const SizedBox(height: 24),
          _count(recap.totalEntries, fg, reduceMotion, 92),
          const SizedBox(height: 6),
          Text(
            'catatan',
            style: TextStyle(color: fg.withAlpha(217), fontSize: 20),
          ),
        ],
      ),
    );
  }

  Widget _busiestMonth(Recap recap, Color fg, bool reduceMotion) {
    final month = recap.busiestMonth;
    return Column(
      children: [
        Text(
          'Bulan teramai',
          textAlign: TextAlign.center,
          style: TextStyle(
            color: fg.withAlpha(217),
            fontSize: 18,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 12),
        if (month == null)
          Expanded(
            child: Center(
              child: Text(
                'Belum ada catatan',
                style: TextStyle(color: fg, fontSize: 24),
              ),
            ),
          )
        else ...[
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              _monthNames[month - 1],
              style: TextStyle(
                color: fg,
                fontSize: 40,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          const SizedBox(height: 4),
          Text(
            '${recap.busiestMonthCount} catatan',
            style: TextStyle(color: fg.withAlpha(217), fontSize: 16),
          ),
          const SizedBox(height: 20),
          Expanded(child: _monthChart(recap, fg, reduceMotion)),
        ],
      ],
    );
  }

  Widget _monthChart(Recap recap, Color fg, bool reduceMotion) {
    var maxCount = 0;
    for (final count in recap.monthCounts) {
      if (count > maxCount) maxCount = count;
    }
    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var i = 0; i < 12; i++)
          Expanded(
            child: Semantics(
              label: '${_monthNames[i]}: ${recap.monthCounts[i]} catatan',
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 2),
                child: Column(
                  children: [
                    Expanded(
                      child: Align(
                        alignment: Alignment.bottomCenter,
                        child: TweenAnimationBuilder<double>(
                          tween: Tween(
                            begin: 0,
                            end: maxCount == 0
                                ? 0
                                : recap.monthCounts[i] / maxCount,
                          ),
                          duration: reduceMotion
                              ? Duration.zero
                              : const Duration(milliseconds: 700),
                          curve: Curves.easeOutCubic,
                          builder: (context, value, _) =>
                              FractionallySizedBox(
                            heightFactor: value,
                            widthFactor: 0.6,
                            child: DecoratedBox(
                              decoration: BoxDecoration(
                                color: recap.busiestMonth == i + 1
                                    ? const Color(0xFFFFD166)
                                    : fg.withAlpha(115),
                                borderRadius: const BorderRadius.vertical(
                                  top: Radius.circular(4),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      _months[i],
                      style: TextStyle(
                        color: fg.withAlpha(217),
                        fontSize: 10,
                        fontWeight: recap.busiestMonth == i + 1
                            ? FontWeight.w700
                            : FontWeight.w400,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }

  Widget _streak(Recap recap, Color fg, bool reduceMotion) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            'Streak terpanjang',
            textAlign: TextAlign.center,
            style: TextStyle(
              color: fg.withAlpha(217),
              fontSize: 18,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 16),
          if (recap.longestStreak == 0)
            Text(
              'Belum ada streak',
              style: TextStyle(
                color: fg,
                fontSize: 28,
                fontWeight: FontWeight.w600,
              ),
            )
          else ...[
            _count(recap.longestStreak, fg, reduceMotion, 96),
            const SizedBox(height: 8),
            Text(
              'hari beruntun',
              style: TextStyle(color: fg.withAlpha(217), fontSize: 20),
            ),
          ],
        ],
      ),
    );
  }

  Widget _mood(Recap recap, Color fg, bool reduceMotion) {
    final mood = recap.topMood;
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            'Mood terbanyak',
            textAlign: TextAlign.center,
            style: TextStyle(
              color: fg.withAlpha(180),
              fontSize: 18,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 20),
          if (mood == null)
            Text(
              'Belum ada mood',
              style: TextStyle(
                color: fg,
                fontSize: 28,
                fontWeight: FontWeight.w600,
              ),
            )
          else ...[
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                _moodLabel(mood),
                style: TextStyle(
                  color: fg,
                  fontSize: 52,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            const SizedBox(height: 16),
            _count(recap.topMoodCount, fg, reduceMotion, 72),
            const SizedBox(height: 4),
            Text(
              'catatan',
              style: TextStyle(color: fg.withAlpha(180), fontSize: 20),
            ),
          ],
        ],
      ),
    );
  }

  Widget _word(Recap recap, Color fg, bool reduceMotion) {
    final word = recap.topWord;
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            'Kata tersering',
            textAlign: TextAlign.center,
            style: TextStyle(
              color: fg.withAlpha(217),
              fontSize: 18,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 20),
          if (word == null)
            Text(
              'Belum ada kata',
              style: TextStyle(
                color: fg,
                fontSize: 28,
                fontWeight: FontWeight.w600,
              ),
            )
          else ...[
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  word,
                  style: TextStyle(
                    color: fg,
                    fontSize: 56,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 16),
            _count(recap.topWordCount, fg, reduceMotion, 72),
            const SizedBox(height: 4),
            Text(
              'kali muncul',
              style: TextStyle(color: fg.withAlpha(217), fontSize: 20),
            ),
          ],
        ],
      ),
    );
  }

  Widget _favoritePhoto(Recap recap, Color fg) {
    final entry = recap.favoritePhotoEntry;
    final file = widget.store.photoFile(entry?.photo);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Foto favorit',
          textAlign: TextAlign.center,
          style: TextStyle(
            color: fg.withAlpha(217),
            fontSize: 18,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 20),
        Expanded(
          child: entry == null || file == null
              ? _noFavorite(fg)
              : ClipRRect(
                  borderRadius: BorderRadius.circular(20),
                  child: Image.file(
                    file,
                    fit: BoxFit.cover,
                    cacheWidth: 1080,
                    errorBuilder: (context, error, stackTrace) =>
                        _noFavorite(fg),
                  ),
                ),
        ),
        if (entry != null && file != null) ...[
          const SizedBox(height: 16),
          Text(
            _formatDate(entry.date),
            textAlign: TextAlign.center,
            style: TextStyle(color: fg.withAlpha(230), fontSize: 16),
          ),
        ],
      ],
    );
  }

  Widget _noFavorite(Color fg) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.star_border, color: fg, size: 64),
          const SizedBox(height: 12),
          Text(
            'Belum ada foto favorit',
            textAlign: TextAlign.center,
            style: TextStyle(color: fg, fontSize: 20),
          ),
        ],
      ),
    );
  }

  Widget _poster(Recap recap, Color fg) {
    final muted = fg.withAlpha(180);
    final fav = recap.favoritePhotoEntry;
    final favFile = widget.store.photoFile(fav?.photo);
    Widget placeholder() => Container(
          width: 96,
          height: 96,
          decoration: BoxDecoration(
            color: fg.withAlpha(26),
            borderRadius: BorderRadius.circular(16),
          ),
          child: Icon(Icons.photo_outlined, color: muted),
        );
    return Center(
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Rekap ${recap.year}',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: fg,
                fontSize: 28,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 24),
            Center(
              child: favFile == null
                  ? placeholder()
                  : ClipRRect(
                      borderRadius: BorderRadius.circular(16),
                      child: Image.file(
                        favFile,
                        width: 96,
                        height: 96,
                        fit: BoxFit.cover,
                        cacheWidth: 256,
                        errorBuilder: (context, error, stackTrace) =>
                            placeholder(),
                      ),
                    ),
            ),
            const SizedBox(height: 24),
            _posterRow(
              'Total',
              '${recap.totalEntries} catatan',
              fg,
              muted,
            ),
            _posterRow(
              'Bulan teramai',
              recap.busiestMonth == null
                  ? '-'
                  : '${_monthNames[recap.busiestMonth! - 1]} '
                      '(${recap.busiestMonthCount})',
              fg,
              muted,
            ),
            _posterRow(
              'Streak',
              '${recap.longestStreak} hari',
              fg,
              muted,
            ),
            _posterRow(
              'Mood terbanyak',
              recap.topMood == null
                  ? '-'
                  : '${_moodLabel(recap.topMood!)} (${recap.topMoodCount})',
              fg,
              muted,
            ),
            _posterRow(
              'Kata tersering',
              recap.topWord == null
                  ? '-'
                  : '${recap.topWord} (${recap.topWordCount})',
              fg,
              muted,
            ),
          ],
        ),
      ),
    );
  }

  Widget _posterRow(String label, String value, Color fg, Color muted) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Text(
              label,
              style: TextStyle(color: muted, fontSize: 14),
            ),
          ),
          const SizedBox(width: 12),
          Flexible(
            child: Text(
              value,
              textAlign: TextAlign.right,
              style: TextStyle(
                color: fg,
                fontSize: 16,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
