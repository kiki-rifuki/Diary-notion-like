import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import 'entry.dart';
import 'entry_store.dart';
import 'mood.dart';
import 'recap.dart';
import 'reply.dart';

const Color _dayInk = Color(0xFF131210);
const Color _dayEmpty = Color(0xFFFF5A1F);
const Color _dayAccent = Color(0xFFFF5A1F);
const Color _chatBg = Color(0xFF131210);
const Color _chatBubble = Color(0xFF2A2824);
const Color _chatText = Color(0xFFF4F1EA);
const Map<String, Color> _dayMoodColors = {
  'seneng': Color(0xFFFFC531),
  'santai': Color(0xFF7DDBA3),
  'capek': Color(0xFFB9A6FF),
  'sedih': Color(0xFF86C5FF),
};

Color _dayColor(String mood) => _dayMoodColors[mood] ?? _dayEmpty;

const Color _paper = Color(0xFFF7F2E7);
const Color _ink = Color(0xFF2A2520);
const Color _accent = Color(0xFFA85237);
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
      home: const HomeScreen(),
    );
  }
}

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key, this.store});

  final EntryStore? store;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  EntryStore? _store;
  List<Entry> _entries = [];
  Map<String, Entry> _byDate = {};
  List<String> _corrupted = [];
  List<String> _days = [];
  int _currentIndex = 0;
  PageController? _controller;
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _store = widget.store;
    _load();
  }

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = _days.isEmpty;
      _error = null;
    });
    try {
      final firstLoad = _store == null;
      final store = _store ?? await EntryStore.open();
      final recovered = firstLoad && widget.store == null
          ? await _recoverLostPhoto(store)
          : null;
      final result = await store.readAll();
      final notifyCorrupted = result.corrupted.isNotEmpty && _corrupted.isEmpty;
      if (!mounted) return;
      setState(() {
        _store = store;
        _entries = result.entries;
        _byDate = {for (final entry in result.entries) entry.date: entry};
        _corrupted = result.corrupted;
        _loading = false;
        if (_days.isEmpty) {
          _days = _buildDays(result.entries);
          final today = EntryStore.today();
          final index = _days.indexOf(today);
          _currentIndex = index < 0 ? _days.length - 1 : index;
          _controller?.dispose();
          _controller = PageController(initialPage: _currentIndex);
        }
      });
      if (recovered != null) {
        _showError(recovered);
      }
      if (notifyCorrupted) {
        _showError('File rusak dilewati: ${result.corrupted.join(', ')}');
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = 'Gagal membaca catatan: $e';
      });
    }
  }

  void _showError(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message)),
    );
  }

  List<String> _buildDays(List<Entry> entries) {
    final now = DateTime.now();
    var start = DateTime(now.year, now.month, now.day);
    var end = start;
    for (final entry in entries) {
      final date = _parseDateString(entry.date);
      if (date == null) continue;
      if (date.isBefore(start)) start = date;
      if (date.isAfter(end)) end = date;
    }
    final first = DateTime.utc(start.year, start.month, start.day);
    final last = DateTime.utc(end.year, end.month, end.day);
    final days = <String>[];
    for (var date = first;
        !date.isAfter(last);
        date = date.add(const Duration(days: 1))) {
      days.add('${date.year.toString().padLeft(4, '0')}-'
          '${date.month.toString().padLeft(2, '0')}-'
          '${date.day.toString().padLeft(2, '0')}');
    }
    return days;
  }

  DateTime? _parseDateString(String value) {
    final parts = value.split('-');
    if (parts.length != 3) return null;
    final year = int.tryParse(parts[0]);
    final month = int.tryParse(parts[1]);
    final day = int.tryParse(parts[2]);
    if (year == null || month == null || day == null) return null;
    return DateTime(year, month, day);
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

  bool _isCorrupted(String date) => _corrupted.contains('$date.json');

  Future<void> _openChat(String date, Entry? entry) async {
    final store = _store;
    if (store == null) return;
    if (_isCorrupted(date)) {
      _showError('File $date.json rusak dan tidak akan ditimpa.');
      return;
    }
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => ChatScreen(
          store: store,
          date: date,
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
      _showError('Gagal mengekspor: $e');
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
      _showError('Gagal menghapus: $e');
      return;
    }
    if (mounted) _load();
  }

  Future<void> _toggleFavorite(Entry entry) async {
    final store = _store;
    if (store == null) return;
    try {
      await store.save(
        Entry(
          date: entry.date,
          text: entry.text,
          mood: entry.mood,
          moodManual: entry.moodManual,
          photo: entry.photo,
          favorite: !entry.favorite,
        ),
      );
    } catch (e) {
      _showError('Gagal menyimpan favorit: $e');
      return;
    }
    if (mounted) _load();
  }

  Future<void> _pickMood(String date, Entry entry) async {
    final mood = await showModalBottomSheet<String>(
      context: context,
      builder: (context) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Pilih mood',
                style: TextStyle(
                  color: _ink,
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final mood in moodValues)
                    ChoiceChip(
                      label: Text(_moodLabel(mood)),
                      selected: entry.mood == mood,
                      onSelected: (_) => Navigator.of(context).pop(mood),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
    if (mood == null || !mounted) return;
    final store = _store;
    if (store == null) return;
    try {
      await store.save(
        Entry(
          date: entry.date,
          text: entry.text,
          mood: mood,
          moodManual: true,
          photo: entry.photo,
          favorite: entry.favorite,
        ),
      );
    } catch (e) {
      _showError('Gagal menyimpan mood: $e');
      return;
    }
    if (mounted) _load();
  }

  Future<void> _managePhoto(String date, Entry? entry) async {
    if (entry?.photo == null) {
      await _pickPhoto(date, entry);
      return;
    }
    final action = await showModalBottomSheet<String>(
      context: context,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.photo_library_outlined),
              title: const Text('Ganti foto'),
              onTap: () => Navigator.of(context).pop('replace'),
            ),
            ListTile(
              leading: const Icon(Icons.delete_outline),
              title: const Text('Hapus foto'),
              onTap: () => Navigator.of(context).pop('remove'),
            ),
          ],
        ),
      ),
    );
    if (!mounted || action == null) return;
    if (action == 'replace') {
      await _pickPhoto(date, entry);
    } else if (action == 'remove' && entry != null) {
      await _removePhoto(entry);
    }
  }

  Future<void> _pickPhoto(String date, Entry? entry) async {
    final store = _store;
    if (store == null) return;
    if (_isCorrupted(date)) {
      _showError('File $date.json rusak dan tidak akan ditimpa.');
      return;
    }
    try {
      await store.setPendingPhotoDate(date);
    } catch (e) {
      _showError('Gagal membuka galeri: $e');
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
      await store.takePendingPhotoDate();
      _showError('Gagal memilih foto: $e');
      return;
    }
    if (picked == null) {
      await store.takePendingPhotoDate();
      return;
    }
    await _applyPhoto(date, entry, picked.path);
    await store.takePendingPhotoDate();
  }

  Future<void> _applyPhoto(String date, Entry? entry, String sourcePath) async {
    final store = _store;
    if (store == null) return;
    String newPhoto;
    try {
      newPhoto = await store.importPhoto(date, sourcePath);
    } catch (e) {
      _showError('Gagal menyimpan foto: $e');
      return;
    }
    try {
      await store.save(
        Entry(
          date: date,
          text: entry?.text ?? '',
          mood: entry?.mood ?? '',
          moodManual: entry?.moodManual ?? false,
          photo: newPhoto,
          favorite: entry?.favorite ?? false,
        ),
      );
    } catch (e) {
      await store.deletePhoto(newPhoto);
      _showError('Gagal menyimpan foto: $e');
      return;
    }
    if (mounted) _load();
  }

  Future<void> _removePhoto(Entry entry) async {
    final store = _store;
    if (store == null) return;
    try {
      if (entry.text.trim().isEmpty) {
        await store.delete(entry.date);
      } else {
        await store.save(
          Entry(
            date: entry.date,
            text: entry.text,
            mood: entry.mood,
            moodManual: entry.moodManual,
            photo: null,
            favorite: entry.favorite,
          ),
        );
      }
    } catch (e) {
      _showError('Gagal menghapus foto: $e');
      return;
    }
    if (mounted) _load();
  }

  @override
  Widget build(BuildContext context) {
    final currentDate = _days.isEmpty
        ? EntryStore.today()
        : _days[_currentIndex.clamp(0, _days.length - 1)];
    final background = _dayColor(_byDate[currentDate]?.mood ?? '');
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.dark,
      child: Scaffold(
        backgroundColor: background,
        body: _loading
            ? const Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    CircularProgressIndicator(),
                    SizedBox(height: 16),
                    Text('Memuat catatan...'),
                  ],
                ),
              )
            : _error != null
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(_error!, textAlign: TextAlign.center),
                          const SizedBox(height: 16),
                          FilledButton(
                            onPressed: _load,
                            child: const Text('Coba lagi'),
                          ),
                        ],
                      ),
                    ),
                  )
                : AnimatedContainer(
                    key: const Key('day-background'),
                    duration: _reduceMotion(context)
                        ? Duration.zero
                        : const Duration(milliseconds: 350),
                    decoration: BoxDecoration(color: background),
                    child: SafeArea(
                      child: Column(
                        children: [
                          _buildTopBar(),
                          Expanded(
                            child: PageView.builder(
                              controller: _controller,
                              itemCount: _days.length,
                              onPageChanged: (index) =>
                                  setState(() => _currentIndex = index),
                              itemBuilder: (context, index) {
                                final date = _days[index];
                                final entry = _byDate[date];
                                return _DayPage(
                                  key: ValueKey(date),
                                  date: date,
                                  entry: entry,
                                  store: _store,
                                  isToday: date == EntryStore.today(),
                                  corrupted: _isCorrupted(date),
                                  onOpenChat: () => _openChat(date, entry),
                                  onPhoto: () => _managePhoto(date, entry),
                                  onFavorite: entry == null
                                      ? null
                                      : () => _toggleFavorite(entry),
                                  onDelete: entry == null
                                      ? null
                                      : () => _confirmDelete(entry),
                                  onMood: entry == null
                                      ? null
                                      : () => _pickMood(date, entry),
                                );
                              },
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
      ),
    );
  }

  Widget _buildTopBar() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
      child: Row(
        children: [
          const Text(
            'Diary',
            style: TextStyle(
              color: _dayInk,
              fontSize: 20,
              fontWeight: FontWeight.w800,
              letterSpacing: -0.5,
            ),
          ),
          const Spacer(),
          TextButton.icon(
            onPressed: _store == null ? null : _openRecap,
            icon: const Icon(Icons.auto_stories_outlined, size: 18),
            label: const Text('Rekap'),
            style: TextButton.styleFrom(
              backgroundColor: _dayInk,
              foregroundColor: Colors.white,
              disabledBackgroundColor: _dayInk.withAlpha(80),
              disabledForegroundColor: Colors.white70,
              shape: const StadiumBorder(),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              textStyle: const TextStyle(
                fontWeight: FontWeight.w800,
                fontSize: 14,
              ),
            ),
          ),
          const SizedBox(width: 8),
          IconButton(
            tooltip: 'Bagikan export',
            onPressed: _entries.isEmpty ? null : _export,
            icon: const Icon(Icons.share_outlined, size: 20),
            style: IconButton.styleFrom(
              backgroundColor: _dayInk,
              foregroundColor: Colors.white,
              disabledBackgroundColor: _dayInk.withAlpha(80),
              disabledForegroundColor: Colors.white70,
              padding: const EdgeInsets.all(10),
              minimumSize: const Size(40, 40),
              shape: const CircleBorder(),
            ),
          ),
        ],
      ),
    );
  }
}

class _DayPage extends StatelessWidget {
  const _DayPage({
    super.key,
    required this.date,
    required this.entry,
    required this.store,
    required this.isToday,
    required this.corrupted,
    required this.onOpenChat,
    required this.onPhoto,
    required this.onFavorite,
    required this.onDelete,
    required this.onMood,
  });

  final String date;
  final Entry? entry;
  final EntryStore? store;
  final bool isToday;
  final bool corrupted;
  final VoidCallback onOpenChat;
  final VoidCallback onPhoto;
  final VoidCallback? onFavorite;
  final VoidCallback? onDelete;
  final VoidCallback? onMood;

  @override
  Widget build(BuildContext context) {
    final entry = this.entry;
    final canEdit = (isToday || entry != null) && !corrupted;
    final parts = date.split('-');
    final dayNumber = int.parse(parts[2]).toString();
    final month = _monthNames[int.parse(parts[1]) - 1];
    final moodText =
        entry != null && entry.mood.isNotEmpty ? ', ${entry.mood}' : '';
    final size = MediaQuery.sizeOf(context);
    final numberSize = math.min(size.width * 0.48, size.height * 0.28);

    final lines = <String>[];
    if (entry != null) {
      for (final line in entry.text.split('\n')) {
        if (line.trim().isNotEmpty) lines.add(line);
      }
    }
    String? mainLine;
    String? restText;
    if (lines.isNotEmpty) {
      var best = 0;
      for (var i = 1; i < lines.length; i++) {
        if (lines[i].length > lines[best].length) best = i;
      }
      mainLine = lines[best];
      final rest = [...lines]..removeAt(best);
      if (rest.isNotEmpty) restText = rest.join('. ');
    }

    final photoFile = entry?.photo == null ? null : store?.photoFile(entry!.photo);
    final heroTag = entry == null ? '' : 'photo-${entry.date}-${entry.photo}';

    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: _reduceMotion(context)
          ? Duration.zero
          : const Duration(milliseconds: 350),
      curve: Curves.easeOutCubic,
      builder: (context, value, child) => Opacity(
        opacity: value,
        child: Transform.translate(
          offset: Offset(0, 24 * (1 - value)),
          child: child,
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              dayNumber,
              style: TextStyle(
                color: _dayInk,
                fontSize: numberSize,
                fontWeight: FontWeight.w800,
                height: 0.85,
                letterSpacing: -0.07 * numberSize,
              ),
            ),
            const SizedBox(height: 4),
            GestureDetector(
              onTap: entry == null || corrupted ? null : onMood,
              child: Text(
                '$month$moodText',
                style: const TextStyle(
                  color: _dayInk,
                  fontSize: 28,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
            const SizedBox(height: 12),
            Expanded(
              child: SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (corrupted)
                      const Text(
                        'Catatan ini rusak dan tidak ditimpa.',
                        style: TextStyle(
                          color: _dayInk,
                          fontSize: 19,
                          fontWeight: FontWeight.w500,
                          height: 1.4,
                        ),
                      )
                    else if (mainLine == null)
                      const Text(
                        'Belum ada cerita.',
                        style: TextStyle(
                          color: _dayInk,
                          fontSize: 34,
                          fontWeight: FontWeight.w800,
                          height: 1.1,
                        ),
                      )
                    else
                      Text(
                        mainLine,
                        style: const TextStyle(
                          color: _dayInk,
                          fontSize: 34,
                          fontWeight: FontWeight.w800,
                          height: 1.1,
                        ),
                      ),
                    if (!corrupted && restText != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 14),
                        child: Text(
                          restText,
                          style: const TextStyle(
                            color: _dayInk,
                            fontSize: 19,
                            fontWeight: FontWeight.w500,
                            height: 1.4,
                          ),
                        ),
                      ),
                    if (!corrupted && photoFile != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 16),
                        child: GestureDetector(
                          onTap: () => Navigator.of(context).push<void>(
                            MaterialPageRoute<void>(
                              builder: (_) => PhotoViewerScreen(
                                photoFile: photoFile,
                                tag: heroTag,
                              ),
                            ),
                          ),
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(18),
                            child: _heroPhoto(
                              context,
                              tag: heroTag,
                              child: Image.file(
                                photoFile,
                                height: 180,
                                width: double.infinity,
                                fit: BoxFit.cover,
                                cacheWidth: 800,
                                errorBuilder: (context, error, stack) =>
                                    const SizedBox.shrink(),
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                _CircleAction(
                  tooltip: entry?.photo != null
                      ? 'Ganti atau hapus foto'
                      : 'Tambah foto',
                  icon: Icons.photo_library_outlined,
                  onPressed: canEdit ? onPhoto : null,
                ),
                const SizedBox(width: 8),
                _CircleAction(
                  tooltip: entry?.favorite == true
                      ? 'Hapus dari favorit'
                      : 'Tandai favorit',
                  icon: entry?.favorite == true
                      ? Icons.star
                      : Icons.star_border,
                  onPressed: corrupted ? null : onFavorite,
                ),
                const SizedBox(width: 8),
                _CircleAction(
                  tooltip: 'Hapus catatan',
                  icon: Icons.delete_outline,
                  onPressed: corrupted ? null : onDelete,
                ),
                const Spacer(),
                FilledButton(
                  onPressed: canEdit ? onOpenChat : null,
                  style: FilledButton.styleFrom(
                    backgroundColor: _dayInk,
                    foregroundColor: Colors.white,
                    disabledBackgroundColor: _dayInk.withAlpha(60),
                    disabledForegroundColor: Colors.white70,
                    shape: const StadiumBorder(),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 22,
                      vertical: 14,
                    ),
                    textStyle: const TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: 16,
                    ),
                  ),
                  child: const Text('Cerita'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _CircleAction extends StatelessWidget {
  const _CircleAction({
    required this.tooltip,
    required this.icon,
    required this.onPressed,
  });

  final String tooltip;
  final IconData icon;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return IconButton(
      tooltip: tooltip,
      onPressed: onPressed,
      icon: Icon(icon, size: 20),
      style: IconButton.styleFrom(
        backgroundColor: _dayInk,
        foregroundColor: Colors.white,
        disabledBackgroundColor: _dayInk.withAlpha(45),
        disabledForegroundColor: Colors.white54,
        padding: const EdgeInsets.all(10),
        minimumSize: const Size(42, 42),
        shape: const CircleBorder(),
      ),
    );
  }
}

class PhotoViewerScreen extends StatelessWidget {
  const PhotoViewerScreen({
    super.key,
    required this.photoFile,
    required this.tag,
  });

  final File photoFile;
  final String tag;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      body: SafeArea(
        child: Stack(
          children: [
            Center(
              child: _heroPhoto(
                context,
                tag: tag,
                child: Image.file(
                  photoFile,
                  fit: BoxFit.contain,
                  errorBuilder: (context, error, stack) => const Text(
                    'Foto tidak ditemukan',
                    style: TextStyle(color: Colors.white),
                  ),
                ),
              ),
            ),
            Positioned(
              top: 8,
              right: 8,
              child: IconButton(
                tooltip: 'Tutup foto',
                onPressed: () => Navigator.of(context).maybePop(),
                icon: const Icon(Icons.close),
                color: Colors.white,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ChatMessage {
  _ChatMessage.mine(this.text) : mine = true;
  _ChatMessage.bot(this.text) : mine = false;

  final bool mine;
  String text;
}

class ChatScreen extends StatefulWidget {
  const ChatScreen({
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
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> {
  final TextEditingController _controller = TextEditingController();
  final List<_ChatMessage> _messages = [];
  final List<String> _recentReplies = [];
  final List<Timer> _replyTimers = [];
  late String _mood;
  late bool _moodManual;
  String? _photo;
  late bool _favorite;

  @override
  void initState() {
    super.initState();
    final initial = widget.initial;
    _mood = initial?.mood ?? '';
    _moodManual = initial?.moodManual == true && _mood.isNotEmpty;
    _photo = initial?.photo;
    _favorite = initial?.favorite ?? false;
    for (final line in (initial?.text ?? '').split('\n')) {
      if (line.trim().isNotEmpty) _messages.add(_ChatMessage.mine(line));
    }
    if (_messages.isEmpty) {
      _messages.add(_ChatMessage.bot('Hari ini gimana?'));
    }
  }

  @override
  void dispose() {
    for (final timer in _replyTimers) {
      timer.cancel();
    }
    _controller.dispose();
    super.dispose();
  }

  List<String> get _userLines => [
        for (final message in _messages)
          if (message.mine) message.text,
      ];

  void _showError(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message)),
    );
  }

  Future<bool> _persist(String text, String mood) async {
    if (text.trim().isEmpty && _photo == null) {
      await widget.store.delete(widget.date);
      return true;
    }
    await widget.store.save(
      Entry(
        date: widget.date,
        text: text,
        mood: mood,
        moodManual: _moodManual && mood.isNotEmpty,
        photo: _photo,
        favorite: _favorite,
      ),
    );
    return false;
  }

  Future<void> _send() async {
    final text = _controller.text.trim();
    if (text.isEmpty) return;
    final newText = [..._userLines, text].join('\n');
    final nextMood = moodFor(
      text: newText,
      mood: _mood,
      moodManual: _moodManual,
      model: widget.model,
    );
    bool removed;
    try {
      removed = await _persist(newText, nextMood);
    } catch (e) {
      _showError('Gagal menyimpan: $e');
      return;
    }
    if (!mounted) return;
    setState(() {
      _messages.add(_ChatMessage.mine(text));
      if (removed) {
        _mood = '';
        _moodManual = false;
        _favorite = false;
      } else {
        _mood = nextMood;
      }
    });
    _controller.clear();
    _scheduleReply(text);
  }

  void _scheduleReply(String text) {
    final delay =
        _reduceMotion(context) ? Duration.zero : const Duration(milliseconds: 450);
    late final Timer timer;
    timer = Timer(delay, () {
      _replyTimers.remove(timer);
      if (!mounted) return;
      final reply = replyFor(
        text,
        model: widget.model,
        recent: _recentReplies,
      );
      _recentReplies.add(reply);
      if (_recentReplies.length > 5) _recentReplies.removeAt(0);
      setState(() => _messages.add(_ChatMessage.bot(reply)));
    });
    _replyTimers.add(timer);
  }

  Future<void> _showLineActions(int index) async {
    final action = await showModalBottomSheet<String>(
      context: context,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.edit_outlined),
              title: const Text('Edit'),
              onTap: () => Navigator.of(context).pop('edit'),
            ),
            ListTile(
              leading: const Icon(Icons.delete_outline),
              title: const Text('Hapus'),
              onTap: () => Navigator.of(context).pop('delete'),
            ),
          ],
        ),
      ),
    );
    if (!mounted || action == null) return;
    if (action == 'edit') {
      await _editLine(index);
    } else if (action == 'delete') {
      await _deleteLine(index);
    }
  }

  Future<void> _editLine(int index) async {
    var value = _messages[index].text;
    final result = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Edit pesan'),
        content: TextFormField(
          initialValue: value,
          autofocus: true,
          maxLines: null,
          onChanged: (text) => value = text,
          decoration: const InputDecoration(hintText: 'Tulis pesan...'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(value),
            child: const Text('Simpan'),
          ),
        ],
      ),
    );
    if (result == null || !mounted) return;
    final trimmed = result.trim();
    if (trimmed == _messages[index].text) return;
    if (trimmed.isEmpty) {
      await _deleteLine(index);
      return;
    }
    final lines = _userLines;
    var lineIndex = 0;
    for (var i = 0; i < index; i++) {
      if (_messages[i].mine) lineIndex++;
    }
    lines[lineIndex] = trimmed;
    final newText = lines.join('\n');
    final nextMood = moodFor(
      text: newText,
      mood: _mood,
      moodManual: _moodManual,
      model: widget.model,
    );
    bool removed;
    try {
      removed = await _persist(newText, nextMood);
    } catch (e) {
      _showError('Gagal menyimpan: $e');
      return;
    }
    if (!mounted) return;
    setState(() {
      _messages[index].text = trimmed;
      if (removed) {
        _mood = '';
        _moodManual = false;
        _favorite = false;
      } else {
        _mood = nextMood;
      }
    });
  }

  Future<void> _deleteLine(int index) async {
    final remainingLines = <String>[];
    for (var i = 0; i < _messages.length; i++) {
      if (i != index && _messages[i].mine) {
        remainingLines.add(_messages[i].text);
      }
    }
    final newText = remainingLines.join('\n');
    final nextMood = moodFor(
      text: newText,
      mood: _mood,
      moodManual: _moodManual,
      model: widget.model,
    );
    bool removed;
    try {
      removed = await _persist(newText, nextMood);
    } catch (e) {
      _showError('Gagal menyimpan: $e');
      return;
    }
    if (!mounted) return;
    setState(() {
      _messages.removeAt(index);
      if (removed) {
        _mood = '';
        _moodManual = false;
        _favorite = false;
      } else {
        _mood = nextMood;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        backgroundColor: _chatBg,
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 12),
            child: Column(
            children: [
              Row(
                children: [
                  const Expanded(
                    child: Text(
                      'Obrolan hari ini',
                      style: TextStyle(
                        color: _chatText,
                        fontSize: 17,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  FilledButton(
                    onPressed: () => Navigator.of(context).maybePop(),
                    style: FilledButton.styleFrom(
                      backgroundColor: _dayAccent,
                      foregroundColor: _dayInk,
                      shape: const StadiumBorder(),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 20,
                        vertical: 12,
                      ),
                      textStyle: const TextStyle(fontWeight: FontWeight.w800),
                    ),
                    child: const Text('Selesai'),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Expanded(
                child: ListView.builder(
                  reverse: true,
                  padding: const EdgeInsets.only(top: 8, bottom: 8),
                  itemCount: _messages.length,
                  itemBuilder: (context, index) {
                    final messageIndex = _messages.length - 1 - index;
                    final message = _messages[messageIndex];
                    return _ChatBubble(
                      key: ObjectKey(message),
                      message: message,
                      onLongPress: message.mine
                          ? () => _showLineActions(messageIndex)
                          : null,
                    );
                  },
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _controller,
                      textInputAction: TextInputAction.send,
                      onSubmitted: (_) => _send(),
                      style: const TextStyle(color: _chatText, fontSize: 17),
                      decoration: InputDecoration(
                        hintText: 'ketik aja..',
                        hintStyle: const TextStyle(color: Color(0xFF9A968E)),
                        filled: true,
                        fillColor: _chatBubble,
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 18,
                          vertical: 13,
                        ),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(99),
                          borderSide: BorderSide.none,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  FilledButton(
                    onPressed: _send,
                    style: FilledButton.styleFrom(
                      backgroundColor: _dayAccent,
                      foregroundColor: _dayInk,
                      shape: const StadiumBorder(),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 20,
                        vertical: 14,
                      ),
                      textStyle: const TextStyle(fontWeight: FontWeight.w800),
                    ),
                    child: const Text('Kirim'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
      ),
    );
  }
}

class _ChatBubble extends StatelessWidget {
  const _ChatBubble({
    super.key,
    required this.message,
    this.onLongPress,
  });

  final _ChatMessage message;
  final VoidCallback? onLongPress;

  @override
  Widget build(BuildContext context) {
    final bubble = Container(
      margin: const EdgeInsets.symmetric(vertical: 4),
      constraints: BoxConstraints(
        maxWidth: (MediaQuery.sizeOf(context).width - 40) * 0.82,
      ),
      padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 10),
      decoration: BoxDecoration(
        color: message.mine ? _dayAccent : _chatBubble,
        borderRadius: BorderRadius.only(
          topLeft: const Radius.circular(22),
          topRight: const Radius.circular(22),
          bottomLeft: Radius.circular(message.mine ? 22 : 5),
          bottomRight: Radius.circular(message.mine ? 5 : 22),
        ),
      ),
      child: Text(
        message.text,
        style: TextStyle(
          color: message.mine ? _dayInk : _chatText,
          fontSize: 17,
          height: 1.3,
        ),
      ),
    );
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: _reduceMotion(context)
          ? Duration.zero
          : const Duration(milliseconds: 250),
      curve: Curves.easeOut,
      builder: (context, value, child) => Opacity(
        opacity: value,
        child: Transform.translate(
          offset: Offset(0, 14 * (1 - value)),
          child: child,
        ),
      ),
      child: Align(
        alignment: message.mine ? Alignment.centerRight : Alignment.centerLeft,
        child: GestureDetector(
          onLongPress: onLongPress,
          child: Semantics(
            button: onLongPress != null,
            hint: onLongPress == null
                ? null
                : 'Tekan lama untuk edit atau hapus',
            child: bubble,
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
