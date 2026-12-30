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
                            _photoRoute(context, photoFile, heroTag),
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
  bool _crisisActive = false;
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
    final reply = replyFor(
      text,
      model: widget.model,
      recent: _recentReplies,
      afterCrisis: _crisisActive,
    );
    if (reply == crisisReply) _crisisActive = true;
    _recentReplies.add(reply);
    if (_recentReplies.length > 5) _recentReplies.removeAt(0);
    final delay =
        _reduceMotion(context) ? Duration.zero : const Duration(milliseconds: 450);
    late final Timer timer;
    timer = Timer(delay, () {
      _replyTimers.remove(timer);
      if (!mounted) return;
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

enum _RecapSlideKind { empty, total, month, mood, word, compact, photo, poster }

class _RecapSlide {
  const _RecapSlide({
    required this.kind,
    required this.color,
    required this.foreground,
  });

  final _RecapSlideKind kind;
  final Color color;
  final Color foreground;
}

const Color _recapLight = Color(0xFFFFF7E8);

Route<void> _photoRoute(BuildContext context, File photoFile, String tag) {
  final reduceMotion = _reduceMotion(context);
  return PageRouteBuilder<void>(
    transitionDuration:
        reduceMotion ? Duration.zero : const Duration(milliseconds: 280),
    reverseTransitionDuration:
        reduceMotion ? Duration.zero : const Duration(milliseconds: 280),
    pageBuilder: (_, __, ___) =>
        PhotoViewerScreen(photoFile: photoFile, tag: tag),
    transitionsBuilder: (_, __, ___, child) => child,
  );
}

String _isoDate(int year, int month, int day) =>
    '${year.toString().padLeft(4, '0')}-'
    '${month.toString().padLeft(2, '0')}-'
    '${day.toString().padLeft(2, '0')}';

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

class _RecapStoryScreenState extends State<RecapStoryScreen>
    with SingleTickerProviderStateMixin {
  final PageController _controller = PageController();
  late final AnimationController _progress;
  int _page = 0;
  bool _pressed = false;

  @override
  void initState() {
    super.initState();
    _progress = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 6),
    )..addStatusListener(_onProgressStatus);
    unawaited(_setSystemUiMode(SystemUiMode.immersiveSticky));
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _syncAuto();
  }

  @override
  void dispose() {
    _progress
      ..removeStatusListener(_onProgressStatus)
      ..dispose();
    _controller.dispose();
    unawaited(_setSystemUiMode(SystemUiMode.edgeToEdge));
    super.dispose();
  }

  bool get _manualOnly {
    final media = MediaQuery.maybeOf(context);
    return _reduceMotion(context) || (media?.accessibleNavigation ?? false);
  }

  List<_RecapSlide> _slides(Recap recap) {
    const ink = _dayInk;
    if (recap.isEmpty) {
      return const [
        _RecapSlide(
          kind: _RecapSlideKind.empty,
          color: _dayInk,
          foreground: _recapLight,
        ),
      ];
    }

    final slides = <_RecapSlide>[
      const _RecapSlide(
        kind: _RecapSlideKind.total,
        color: Color(0xFFFFC531),
        foreground: ink,
      ),
    ];
    if (recap.totalEntries <= 3) {
      if (recap.busiestMonth != null) {
        slides.add(
          const _RecapSlide(
            kind: _RecapSlideKind.compact,
            color: Color(0xFF7DDBA3),
            foreground: ink,
          ),
        );
      }
    } else {
      if (recap.busiestMonth != null) {
        slides.add(
          const _RecapSlide(
            kind: _RecapSlideKind.month,
            color: Color(0xFF7DDBA3),
            foreground: ink,
          ),
        );
      }
      if (recap.topMood != null) {
        slides.add(
          const _RecapSlide(
            kind: _RecapSlideKind.mood,
            color: Color(0xFFB9A6FF),
            foreground: ink,
          ),
        );
      }
      if (recap.topWord != null) {
        slides.add(
          const _RecapSlide(
            kind: _RecapSlideKind.word,
            color: Color(0xFFFF5A1F),
            foreground: ink,
          ),
        );
      }
    }
    if (recap.favoritePhotoEntry != null) {
      slides.add(
        const _RecapSlide(
          kind: _RecapSlideKind.photo,
          color: _dayInk,
          foreground: _recapLight,
        ),
      );
    }
    slides.add(
      const _RecapSlide(
        kind: _RecapSlideKind.poster,
        color: _dayInk,
        foreground: _recapLight,
      ),
    );
    return slides;
  }

  void _onProgressStatus(AnimationStatus status) {
    if (status == AnimationStatus.completed && mounted) {
      _goTo(_page + 1);
    }
  }

  void _syncAuto({bool reset = false}) {
    if (!mounted) return;
    final slides = _slides(widget.recap);
    final current = slides[_page.clamp(0, slides.length - 1)];
    final canRun = !_manualOnly &&
        !_pressed &&
        slides.length > 1 &&
        _page < slides.length - 1 &&
        current.kind != _RecapSlideKind.empty &&
        current.kind != _RecapSlideKind.poster;
    if (!canRun) {
      _progress.stop();
      if (reset) _progress.value = 0;
      return;
    }
    if (reset || _progress.value >= 1) _progress.value = 0;
    if (!_progress.isAnimating) _progress.forward();
  }

  void _pause() {
    _pressed = true;
    _progress.stop();
  }

  void _resume() {
    _pressed = false;
    _syncAuto();
  }

  void _goTo(int target) {
    final slides = _slides(widget.recap);
    _progress.stop();
    _progress.value = 0;
    if (target < 0 || target >= slides.length) {
      _syncAuto();
      return;
    }
    if (_reduceMotion(context) || !_controller.hasClients) {
      if (_controller.hasClients) _controller.jumpToPage(target);
      if (_page != target) setState(() => _page = target);
      _syncAuto(reset: true);
      return;
    }
    unawaited(
      _controller.animateToPage(
        target,
        duration: const Duration(milliseconds: 280),
        curve: Curves.easeOutCubic,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final slides = _slides(widget.recap);
    final page = _page.clamp(0, slides.length - 1);
    final slide = slides[page];
    final manualOnly = _manualOnly;
    final pageWidth = MediaQuery.sizeOf(context).width;

    return Scaffold(
      backgroundColor: slide.color,
      body: Stack(
        children: [
          Positioned.fill(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTapUp: (details) {
                final target = details.localPosition.dx < pageWidth * 0.35
                    ? page - 1
                    : page + 1;
                _goTo(target);
              },
              onLongPressStart: (_) {},
              child: Listener(
                behavior: HitTestBehavior.opaque,
                onPointerDown: (_) => _pause(),
                onPointerUp: (_) => _resume(),
                onPointerCancel: (_) => _resume(),
                child: PageView.builder(
                  controller: _controller,
                  itemCount: slides.length,
                  onPageChanged: (index) {
                    setState(() => _page = index);
                    _syncAuto(reset: true);
                  },
                  itemBuilder: (context, index) {
                    final item = slides[index];
                    return ColoredBox(
                      color: item.color,
                      child: SafeArea(
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(24, 58, 24, 28),
                          child: _slideBody(context, item),
                        ),
                      ),
                    );
                  },
                ),
              ),
            ),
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
                        child: AnimatedBuilder(
                          animation: _progress,
                          builder: (context, _) {
                            final timed = !manualOnly &&
                                slides.length > 1 &&
                                slide.kind != _RecapSlideKind.empty &&
                                slide.kind != _RecapSlideKind.poster;
                            final value = timed
                                ? _progress.value.clamp(0.0, 1.0).toDouble()
                                : 1.0;
                            return LinearProgressIndicator(
                              value: value,
                              minHeight: 4,
                              backgroundColor: slide.foreground.withAlpha(64),
                              valueColor:
                                  AlwaysStoppedAnimation<Color>(slide.foreground),
                            );
                          },
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: 'Tutup rekap',
                      icon: const Icon(Icons.close),
                      color: slide.foreground,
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

  Widget _slideBody(BuildContext context, _RecapSlide slide) {
    final recap = widget.recap;
    return switch (slide.kind) {
      _RecapSlideKind.empty => _emptySlide(context, recap),
      _RecapSlideKind.total => _totalSlide(context, recap),
      _RecapSlideKind.month => _monthSlide(context, recap),
      _RecapSlideKind.mood => _moodSlide(context, recap),
      _RecapSlideKind.word => _wordSlide(context, recap),
      _RecapSlideKind.compact => _compactSlide(context, recap),
      _RecapSlideKind.photo => _photoSlide(context, recap),
      _RecapSlideKind.poster => _posterSlide(context, recap),
    };
  }

  Widget _enter(
    BuildContext context,
    Widget child, {
    int order = 0,
    double distance = 28,
  }) {
    if (_reduceMotion(context)) return child;
    final delay = order * 70;
    final total = 420 + delay;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: Duration(milliseconds: total),
      curve: Interval(delay / total, 1, curve: Curves.easeOutCubic),
      builder: (context, value, child) => Opacity(
        opacity: value,
        child: Transform.translate(
          offset: Offset(0, distance * (1 - value)),
          child: child,
        ),
      ),
      child: child,
    );
  }

  Widget _countUp(
    BuildContext context,
    int value,
    Color color,
    double fontSize, {
    double height = 1,
    FontWeight weight = FontWeight.w800,
  }) {
    final style = TextStyle(
      color: color,
      fontSize: fontSize,
      fontWeight: weight,
      height: height,
    );
    if (_reduceMotion(context)) {
      return Text('$value', style: style);
    }
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: value.toDouble()),
      duration: const Duration(milliseconds: 900),
      curve: Curves.easeOutCubic,
      builder: (context, current, _) =>
          Text('${current.round()}', style: style),
    );
  }

  Widget _emptySlide(BuildContext context, Recap recap) {
    return Center(
      child: _enter(
        context,
        Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.auto_stories_outlined,
                color: _recapLight, size: 56),
            const SizedBox(height: 20),
            Text(
              'Belum ada catatan di ${recap.year}',
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: _recapLight,
                fontSize: 24,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _totalSlide(BuildContext context, Recap recap) {
    const ink = _dayInk;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _enter(
          context,
          Text(
            'REKAP ${recap.year}',
            style: const TextStyle(
              color: ink,
              fontSize: 18,
              fontWeight: FontWeight.w800,
              letterSpacing: 1.4,
            ),
          ),
          order: 0,
        ),
        const SizedBox(height: 8),
        Expanded(
          flex: 5,
          child: _enter(
            context,
            FittedBox(
              fit: BoxFit.contain,
              alignment: Alignment.centerLeft,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  _countUp(
                    context,
                    recap.totalEntries,
                    ink,
                    168,
                    height: 0.8,
                    weight: FontWeight.w900,
                  ),
                  const SizedBox(width: 12),
                  const Padding(
                    padding: EdgeInsets.only(bottom: 20),
                    child: Text(
                      'catatan',
                      style: TextStyle(
                        color: ink,
                        fontSize: 34,
                        fontWeight: FontWeight.w800,
                        height: 1,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            order: 1,
          ),
        ),
        const SizedBox(height: 4),
        _enter(
          context,
          Text(
            '${recap.entryDates.length} hari terisi',
            style: TextStyle(
              color: ink.withAlpha(190),
              fontSize: 16,
              fontWeight: FontWeight.w700,
            ),
          ),
          order: 2,
        ),
        const SizedBox(height: 10),
        Expanded(
          flex: 6,
          child: _enter(
            context,
            _DayDotGrid(year: recap.year, entryDates: recap.entryDates),
            order: 3,
            distance: 18,
          ),
        ),
      ],
    );
  }

  Widget _monthSlide(BuildContext context, Recap recap) {
    const ink = _dayInk;
    final month = recap.busiestMonth!;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _enter(
          context,
          Text(
            'Bulan teramai',
            style: TextStyle(
              color: ink.withAlpha(190),
              fontSize: 16,
              fontWeight: FontWeight.w800,
            ),
          ),
          order: 0,
        ),
        const SizedBox(height: 2),
        Expanded(
          flex: 5,
          child: _enter(
            context,
            FittedBox(
              fit: BoxFit.contain,
              alignment: Alignment.centerLeft,
              child: Text(
                _monthNames[month - 1],
                style: const TextStyle(
                  color: ink,
                  fontSize: 116,
                  fontWeight: FontWeight.w900,
                  height: 0.86,
                  letterSpacing: -5,
                ),
              ),
            ),
            order: 1,
          ),
        ),
        const SizedBox(height: 2),
        _enter(
          context,
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              _countUp(context, recap.busiestMonthCount, ink, 26,
                  weight: FontWeight.w900),
              const SizedBox(width: 6),
              const Text(
                'catatan',
                style: TextStyle(
                  color: ink,
                  fontSize: 22,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ],
          ),
          order: 2,
        ),
        const SizedBox(height: 12),
        Expanded(
          flex: 5,
          child: _enter(
            context,
            _monthChart(context, recap, ink),
            order: 3,
            distance: 18,
          ),
        ),
      ],
    );
  }

  Widget _monthChart(BuildContext context, Recap recap, Color fg) {
    var maxCount = 0;
    for (final count in recap.monthCounts) {
      if (count > maxCount) maxCount = count;
    }
    final reduceMotion = _reduceMotion(context);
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
                            end: recap.monthCounts[i] == 0
                                ? 0
                                : math.max(
                                    0.08,
                                    recap.monthCounts[i] /
                                        (maxCount == 0 ? 1 : maxCount),
                                  ),
                          ),
                          duration: reduceMotion
                              ? Duration.zero
                              : const Duration(milliseconds: 700),
                          curve: Curves.easeOutCubic,
                          builder: (context, value, _) =>
                              FractionallySizedBox(
                            heightFactor: value,
                            widthFactor: 0.58,
                            child: DecoratedBox(
                              decoration: BoxDecoration(
                                color: recap.busiestMonth == i + 1
                                    ? fg
                                    : fg.withAlpha(85),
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
                        color: fg,
                        fontSize: 11,
                        fontWeight: recap.busiestMonth == i + 1
                            ? FontWeight.w900
                            : FontWeight.w600,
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

  Widget _moodSlide(BuildContext context, Recap recap) {
    const ink = _dayInk;
    final totalMood = recap.moodCounts.values.fold<int>(0, (a, b) => a + b);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _enter(
          context,
          Text(
            'Mood terbanyak',
            style: TextStyle(
              color: ink.withAlpha(190),
              fontSize: 16,
              fontWeight: FontWeight.w800,
            ),
          ),
          order: 0,
        ),
        Expanded(
          flex: 3,
          child: _enter(
            context,
            FittedBox(
              fit: BoxFit.contain,
              alignment: Alignment.centerLeft,
              child: Text(
                _moodLabel(recap.topMood!),
                style: const TextStyle(
                  color: ink,
                  fontSize: 108,
                  fontWeight: FontWeight.w900,
                  height: 0.86,
                  letterSpacing: -5,
                ),
              ),
            ),
            order: 1,
          ),
        ),
        const SizedBox(height: 4),
        _enter(
          context,
          Text(
            '${recap.topMoodCount} dari $totalMood catatan',
            style: const TextStyle(
              color: ink,
              fontSize: 18,
              fontWeight: FontWeight.w800,
            ),
          ),
          order: 2,
        ),
        const SizedBox(height: 10),
        Expanded(
          flex: 6,
          child: _enter(
            context,
            _moodCircles(recap),
            order: 3,
            distance: 18,
          ),
        ),
      ],
    );
  }

  Widget _moodCircles(Recap recap) {
    final counts = recap.moodCounts;
    final active = [
      for (final mood in moodValues)
        if ((counts[mood] ?? 0) > 0) mood,
    ];
    var maxCount = 1;
    for (final mood in active) {
      if ((counts[mood] ?? 0) > maxCount) maxCount = counts[mood]!;
    }
    return LayoutBuilder(
      builder: (context, constraints) {
        final maxDiameter = math.max(
          24.0,
          math.min(constraints.maxWidth / 2 - 8, constraints.maxHeight / 2 - 8),
        );
        return Center(
          child: Wrap(
            alignment: WrapAlignment.center,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 12,
            runSpacing: 12,
            children: [
              for (final mood in active)
                _moodCircle(
                  mood,
                  counts[mood] ?? 0,
                  maxDiameter *
                      (0.55 + 0.45 * (counts[mood] ?? 0) / maxCount),
                ),
            ],
          ),
        );
      },
    );
  }

  Widget _moodCircle(
    String mood,
    int count,
    double diameter,
  ) {
    return Container(
      width: diameter,
      height: diameter,
      decoration: BoxDecoration(
        color: _dayMoodColors[mood],
        shape: BoxShape.circle,
        border: Border.all(color: _dayInk, width: 3),
      ),
      alignment: Alignment.center,
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Padding(
          padding: EdgeInsets.all(diameter * 0.12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                _moodLabel(mood),
                style: TextStyle(
                  color: _dayInk,
                  fontSize: diameter * 0.16,
                  fontWeight: FontWeight.w800,
                ),
              ),
              Text(
                '$count',
                style: TextStyle(
                  color: _dayInk,
                  fontSize: diameter * 0.32,
                  fontWeight: FontWeight.w900,
                  height: 0.95,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _wordSlide(BuildContext context, Recap recap) {
    const ink = _dayInk;
    final word = recap.topWord!;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _enter(
          context,
          Text(
            'Kata tersering',
            style: TextStyle(
              color: ink.withAlpha(190),
              fontSize: 16,
              fontWeight: FontWeight.w800,
            ),
          ),
          order: 0,
        ),
        Expanded(
          flex: 6,
          child: _enter(
            context,
            ExcludeSemantics(
              child: Column(
                children: [
                  for (var i = 0; i < 4; i++)
                    Expanded(
                      child: FittedBox(
                        fit: BoxFit.contain,
                        child: Text(
                          word,
                          style: TextStyle(
                            color: i.isEven ? ink : ink.withAlpha(150),
                            fontSize: 160,
                            fontWeight: FontWeight.w900,
                            height: 0.82,
                            letterSpacing: -7,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
            order: 1,
            distance: 36,
          ),
        ),
        const SizedBox(height: 8),
        _enter(
          context,
          Semantics(
            label: 'Kata tersering: $word, ${recap.topWordCount} kali muncul',
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  _countUp(
                    context,
                    recap.topWordCount,
                    ink,
                    58,
                    height: 0.9,
                    weight: FontWeight.w900,
                  ),
                  const SizedBox(width: 8),
                  const Padding(
                    padding: EdgeInsets.only(bottom: 6),
                    child: Text(
                      'kali muncul',
                      style: TextStyle(
                        color: ink,
                        fontSize: 24,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          order: 2,
        ),
      ],
    );
  }

  Widget _compactSlide(BuildContext context, Recap recap) {
    const ink = _dayInk;
    final facts = <Widget>[];
    if (recap.busiestMonth != null) {
      facts.add(
        _compactFact(
          context,
          'Bulan teramai',
          _monthNames[recap.busiestMonth! - 1],
          recap.busiestMonthCount,
          'catatan',
        ),
      );
    }
    if (recap.topMood != null) {
      facts.add(
        _compactFact(
          context,
          'Mood terbanyak',
          _moodLabel(recap.topMood!),
          recap.topMoodCount,
          'catatan',
        ),
      );
    }
    if (recap.topWord != null) {
      facts.add(
        _compactFact(
          context,
          'Kata tersering',
          recap.topWord!,
          recap.topWordCount,
          'kali',
        ),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _enter(
          context,
          Text(
            'Rekap singkat',
            style: TextStyle(
              color: ink.withAlpha(190),
              fontSize: 16,
              fontWeight: FontWeight.w800,
            ),
          ),
          order: 0,
        ),
        const SizedBox(height: 4),
        Expanded(
          child: Column(
            children: [
              for (var i = 0; i < facts.length; i++)
                Expanded(
                  child: _enter(
                    context,
                    Center(child: facts[i]),
                    order: i + 1,
                    distance: 18,
                  ),
                ),
            ],
          ),
        ),
        _enter(
          context,
          Text(
            '${recap.totalEntries} catatan di ${recap.year}',
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: ink,
              fontSize: 15,
              fontWeight: FontWeight.w800,
            ),
          ),
          order: facts.length + 1,
        ),
      ],
    );
  }

  Widget _compactFact(
    BuildContext context,
    String label,
    String value,
    int count,
    String unit,
  ) {
    const ink = _dayInk;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          label,
          style: TextStyle(
            color: ink.withAlpha(180),
            fontSize: 13,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 2),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              value,
              style: const TextStyle(
                color: ink,
                fontSize: 34,
                fontWeight: FontWeight.w900,
                height: 0.95,
                letterSpacing: -1,
              ),
            ),
          ),
        ),
        const SizedBox(height: 2),
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            _countUp(context, count, ink, 16),
            const SizedBox(width: 4),
            Text(
              unit,
              style: const TextStyle(
                color: ink,
                fontSize: 16,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _photoSlide(BuildContext context, Recap recap) {
    final entry = recap.favoritePhotoEntry!;
    final file = widget.store.photoFile(entry.photo);
    final tag = 'recap-photo-${entry.date}-${entry.photo}';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _enter(
          context,
          const Text(
            'Foto favorit',
            style: TextStyle(
              color: _recapLight,
              fontSize: 16,
              fontWeight: FontWeight.w800,
            ),
          ),
          order: 0,
        ),
        const SizedBox(height: 12),
        Expanded(
          child: _enter(
            context,
            file == null
                ? _missingPhoto()
                : GestureDetector(
                    key: const ValueKey('recap-photo'),
                    onTap: () => Navigator.of(context).push<void>(
                      _photoRoute(context, file, tag),
                    ),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(18),
                      child: _heroPhoto(
                        context,
                        tag: tag,
                        child: Image.file(
                          file,
                          width: double.infinity,
                          height: double.infinity,
                          fit: BoxFit.cover,
                          cacheWidth: 1080,
                          errorBuilder: (context, error, stackTrace) =>
                              _missingPhoto(),
                        ),
                      ),
                    ),
                  ),
            order: 1,
            distance: 20,
          ),
        ),
        const SizedBox(height: 14),
        _enter(
          context,
          Text(
            _formatDate(entry.date),
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: _recapLight,
              fontSize: 16,
              fontWeight: FontWeight.w700,
            ),
          ),
          order: 2,
        ),
      ],
    );
  }

  Widget _missingPhoto() {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.photo_outlined, color: _recapLight, size: 56),
          const SizedBox(height: 12),
          Text(
            'Foto tidak ditemukan',
            textAlign: TextAlign.center,
            style: TextStyle(color: _recapLight.withAlpha(210), fontSize: 18),
          ),
        ],
      ),
    );
  }

  Widget _posterSlide(BuildContext context, Recap recap) {
    final fav = recap.favoritePhotoEntry;
    final favFile = widget.store.photoFile(fav?.photo);
    final month = recap.busiestMonth;
    final rows = <Widget>[
      _posterRow(
        context,
        'Bulan teramai',
        month == null
            ? '-'
            : '${_monthNames[month - 1]} · ${recap.busiestMonthCount}',
        order: 4,
      ),
      _posterRow(
        context,
        'Mood terbanyak',
        recap.topMood == null
            ? '-'
            : '${_moodLabel(recap.topMood!)} · ${recap.topMoodCount}',
        order: 5,
      ),
      _posterRow(
        context,
        'Kata tersering',
        recap.topWord == null
            ? '-'
            : '${recap.topWord} · ${recap.topWordCount}',
        order: 6,
      ),
      _posterRow(
        context,
        'Streak terpanjang',
        '${recap.longestStreak} hari',
        order: 7,
      ),
    ];
    return SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _enter(
            context,
            const Text(
              'POSTER TAHUNAN',
              style: TextStyle(
                color: _recapLight,
                fontSize: 14,
                fontWeight: FontWeight.w800,
                letterSpacing: 2,
              ),
            ),
            order: 0,
          ),
          _enter(
            context,
            FittedBox(
              fit: BoxFit.contain,
              alignment: Alignment.centerLeft,
              child: Text(
                '${recap.year}',
                style: const TextStyle(
                  color: _recapLight,
                  fontSize: 118,
                  fontWeight: FontWeight.w900,
                  height: 0.82,
                  letterSpacing: -6,
                ),
              ),
            ),
            order: 1,
          ),
          const SizedBox(height: 4),
          _enter(
            context,
            Text(
              '${recap.totalEntries} catatan',
              style: const TextStyle(
                color: _recapLight,
                fontSize: 28,
                fontWeight: FontWeight.w900,
                height: 1,
              ),
            ),
            order: 2,
          ),
          const SizedBox(height: 18),
          _enter(
            context,
            Divider(color: _recapLight.withAlpha(60), height: 1),
            order: 3,
          ),
          const SizedBox(height: 8),
          ...rows,
          if (favFile != null) ...[
            const SizedBox(height: 14),
            _enter(
              context,
              Center(
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(16),
                  child: Image.file(
                    favFile,
                    width: 112,
                    height: 112,
                    fit: BoxFit.cover,
                    cacheWidth: 320,
                    errorBuilder: (context, error, stackTrace) =>
                        const SizedBox.shrink(),
                  ),
                ),
              ),
              order: 8,
            ),
          ],
        ],
      ),
    );
  }

  Widget _posterRow(
    BuildContext context,
    String label,
    String value, {
    required int order,
  }) {
    return _enter(
      context,
      Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Text(
                label,
                style: TextStyle(
                  color: _recapLight.withAlpha(170),
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            const SizedBox(width: 12),
            Flexible(
              child: Text(
                value,
                textAlign: TextAlign.right,
                style: const TextStyle(
                  color: _recapLight,
                  fontSize: 17,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          ],
        ),
      ),
      order: order,
    );
  }
}

class _DayDotGrid extends StatelessWidget {
  const _DayDotGrid({required this.year, required this.entryDates});

  final int year;
  final Set<String> entryDates;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final cell = math.min(constraints.maxWidth / 12, constraints.maxHeight / 31);
        final dot = cell * 0.56;
        return Semantics(
          label: 'Grid hari tercatat',
          child: ExcludeSemantics(
            child: Center(
              child: SizedBox(
                width: cell * 12,
                height: cell * 31,
                child: Column(
                  children: [
                    for (var day = 1; day <= 31; day++)
                      Expanded(
                        child: Row(
                          children: [
                            for (var month = 1; month <= 12; month++)
                              Expanded(
                                child: _cell(month, day, dot),
                              ),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _cell(int month, int day, double dot) {
    final daysInMonth = DateTime.utc(year, month + 1, 0).day;
    if (day > daysInMonth) return const SizedBox.expand();
    final date = _isoDate(year, month, day);
    final filled = entryDates.contains(date);
    return Center(
      child: Container(
        key: ValueKey('recap-day-$date'),
        width: dot,
        height: dot,
        decoration: BoxDecoration(
          color: filled ? _dayInk : _dayInk.withAlpha(40),
          shape: BoxShape.circle,
        ),
      ),
    );
  }
}
