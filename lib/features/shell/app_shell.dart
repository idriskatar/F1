import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/services/update_service.dart';
import '../../core/theme/app_theme.dart';
import '../../data/remote/jolpica_repository.dart';
import '../../data/remote/news_repository.dart';
import '../../data/remote/replay_repository.dart';
import '../calendar/calendar_screen.dart';
import '../home/home_screen.dart';
import '../more/more_screen.dart';
import '../news/news_screen.dart';
import '../replay/replay_screen.dart';
import '../results/results_screen.dart';
import '../../shared/widgets/responsive.dart';
import '../../shared/widgets/update_dialog.dart';
import 'shell_page_opener.dart';

class AppShell extends StatefulWidget {
  const AppShell({
    super.key,
    this.repository,
    this.newsRepository,
    this.replayRepository,
    this.clock,
    this.themeId = 'dark',
    this.onThemeChanged,
    this.autoCheckUpdate = false,
    this.updateChecker,
  });

  final JolpicaRepository? repository;
  final NewsRepository? newsRepository;
  final ReplayRepository? replayRepository;
  final DateTime Function()? clock;
  final String themeId;
  final ValueChanged<String>? onThemeChanged;

  /// true ise açılışta sessizce yeni sürüm kontrolü yapılır.
  final bool autoCheckUpdate;

  /// Testlerde sahte güncelleme yanıtı vermek için; boşsa [checkForUpdate] kullanılır.
  final Future<UpdateInfo?> Function()? updateChecker;

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  int _index = 0;
  late final JolpicaRepository _repository;
  late final bool _ownsRepository;
  late final NewsRepository _news;
  late final bool _ownsNews;
  late final ReplayRepository _replayRepository;
  late final bool _ownsReplayRepository;

  /// Sol raydaki mini bilgi kartı için tek seferlik yaklaşan yarış sorgusu (yalnızca masaüstü).
  Future<NextRaceData>? _nextRace;

  /// Masaüstünde alt sayfalar (yarış detayı, Ayarlar) sol rayın sağında açılır.
  Widget? _subPage;

  /// Açılışta yeni sürüm bulunduysa şeritte gösterilir; kullanıcı kapatınca null olur.
  UpdateInfo? _availableUpdate;

  @override
  void initState() {
    super.initState();
    _ownsRepository = widget.repository == null;
    _repository = widget.repository ?? JolpicaRepository();
    _ownsNews = widget.newsRepository == null;
    _news = widget.newsRepository ?? NewsRepository();
    _ownsReplayRepository = widget.replayRepository == null;
    _replayRepository = widget.replayRepository ?? ReplayRepository();

    // Masaüstünde pencere odağı nerede olursa olsun klavye kısayolları çalışsın.
    HardwareKeyboard.instance.addHandler(_handleKeyEvent);

    if (widget.autoCheckUpdate || widget.updateChecker != null) {
      _checkStartupUpdate();
    }
  }

  Future<void> _checkStartupUpdate() async {
    final checker = widget.updateChecker ?? checkForUpdate;
    final info = await checker();
    if (mounted && info != null) {
      setState(() => _availableUpdate = info);
    }
  }

  /// Dar pencerelerde (telefon) alt gezinme çubuğu, geniş pencerelerde yan ray kullanılır.
  bool _isMobile(BuildContext context) {
    if (kIsWeb) return false;
    return !isDesktopLayout(context);
  }

  List<Widget> _screens() => [
      HomeScreen(
        repository: _repository,
        newsRepository: _news,
        clock: widget.clock,
        onOpenTab: (value) => setState(() => _index = value),
      ),
      CalendarScreen(repository: _repository, clock: widget.clock),
      NewsScreen(repository: _news),
      ResultsScreen(repository: _repository),
      ReplayScreen(repository: _replayRepository, embedded: true, active: _index == 4),
    ];

  void _openPage(Widget page) {
    if (!_isMobile(context)) {
      setState(() => _subPage = page);
    } else {
      Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => page));
    }
  }

  void _openMore() {
    _openPage(MoreScreen(
      themeId: widget.themeId,
      onThemeChanged: widget.onThemeChanged ?? (_) {},
      embedded: !_isMobile(context),
    ));
  }

  void _selectTab(int index) {
    if (index >= 0 && index < 5) {
      setState(() {
        _subPage = null;
        _index = index;
      });
    }
  }

  /// Masaüstü klavye kısayolları:
  /// Ctrl/Cmd+1..5 sekmeler, Ctrl/Cmd+M menü, Esc açık sayfayı kapatır ya da
  /// ana sayfaya döner.
  bool _handleKeyEvent(KeyEvent event) {
    if (event is! KeyDownEvent || !mounted) return false;
    // Açık bir alt sayfa (yarış detayı, replay, Ayarlar vb.) varsa sekme kısayolları devre dışı kalır.
    final hasSubRoute = _subPage != null || (Navigator.maybeOf(context)?.canPop() ?? false);
    final shortcut = HardwareKeyboard.instance.isControlPressed || HardwareKeyboard.instance.isMetaPressed;

    if (shortcut) {
      if (hasSubRoute) return false;
      if (event.logicalKey == LogicalKeyboardKey.digit1) {
        _selectTab(0);
      } else if (event.logicalKey == LogicalKeyboardKey.digit2) {
        _selectTab(1);
      } else if (event.logicalKey == LogicalKeyboardKey.digit3) {
        _selectTab(2);
      } else if (event.logicalKey == LogicalKeyboardKey.digit4) {
        _selectTab(3);
      } else if (event.logicalKey == LogicalKeyboardKey.digit5) {
        _selectTab(4);
      } else if (event.logicalKey == LogicalKeyboardKey.keyM) {
        _openMore();
      }
    } else if (event.logicalKey == LogicalKeyboardKey.escape) {
      if (Navigator.maybeOf(context)?.canPop() ?? false) {
        Navigator.of(context).maybePop();
      } else if (_subPage != null) {
        setState(() => _subPage = null);
      } else if (_index != 0) {
        _selectTab(0);
      }
    }
    return false;
  }

  @override
  void dispose() {
    HardwareKeyboard.instance.removeHandler(_handleKeyEvent);
    if (_ownsRepository) _repository.close();
    if (_ownsNews) _news.close();
    if (_ownsReplayRepository) _replayRepository.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isMobile = _isMobile(context);
    if (!isMobile) _nextRace ??= _repository.nextRace(now: widget.clock?.call());
    final railInfo = isMobile
        ? null
        : FutureBuilder<NextRaceData>(
            future: _nextRace,
            builder: (context, snapshot) {
              final race = snapshot.data?.race;
              return Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: AppColors.surface,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: AppColors.border),
                ),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('YAKLAŞAN YARIŞ', style: TextStyle(color: AppColors.red, fontSize: 9, fontWeight: FontWeight.w900, letterSpacing: 1)),
                  const SizedBox(height: 5),
                  Text(
                    race?.name ?? 'Takvim yükleniyor…',
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w800),
                  ),
                  if (race != null) ...[
                    const SizedBox(height: 2),
                    Text(race.dateLabel, style: TextStyle(color: AppColors.muted, fontSize: 10)),
                  ],
                ]),
              );
            },
          );
    return PopScope<Object?>(
      canPop: Navigator.of(context).canPop() || _index == 0,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop && _index != 0) setState(() => _index = 0);
      },
      child: Scaffold(
        // Masaüstünde üstte boş bir AppBar şeridi kalmasın; marka sol rayda zaten var.
        appBar: !isMobile
            ? null
            : AppBar(
                leading: IconButton(
                  tooltip: 'Menü',
                  icon: const Icon(Icons.menu_rounded),
                  onPressed: _openMore,
                ),
                title: Row(mainAxisSize: MainAxisSize.min, children: [
                  Container(
                    width: 30,
                    height: 26,
                    decoration: BoxDecoration(color: const Color(0xFFE10600), borderRadius: BorderRadius.circular(6)),
                    child: const Icon(Icons.flag_rounded, color: Colors.white, size: 17),
                  ),
                  const SizedBox(width: 9),
                  const Text('F1 TRACKER', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w900, letterSpacing: 1.3)),
                ]),
              ),
        body: isMobile
            ? Column(children: [
                if (_availableUpdate != null)
                  UpdateBanner(
                    info: _availableUpdate!,
                    onInspect: () => showUpdateDialog(context, _availableUpdate!),
                    onDismiss: () => setState(() => _availableUpdate = null),
                  ),
                Expanded(child: IndexedStack(index: _index, children: _screens())),
              ])
            : Padding(
                // Kartların ve menünün dört yanında dengeli boşluk; başlık çubuğuna yapışmaz.
                padding: const EdgeInsets.all(12),
                child: Row(children: [
                  _DesktopNavigationRail(
                    index: _index,
                    onSelected: _selectTab,
                    onOpenMore: _openMore,
                    compact: _subPage is ReplayPlayerScreen,
                    infoCard: railInfo,
                  ),
                  const VerticalDivider(width: 1, thickness: 1),
                  Expanded(
                    child: Column(children: [
                      if (_availableUpdate != null)
                        UpdateBanner(
                          info: _availableUpdate!,
                          onInspect: () => showUpdateDialog(context, _availableUpdate!),
                          onDismiss: () => setState(() => _availableUpdate = null),
                        ),
                      Expanded(
                        child: ShellPageOpener(
                          open: _openPage,
                          child: _subPage != null ? _subPage! : IndexedStack(index: _index, children: _screens()),
                        ),
                      ),
                    ]),
                  ),
                ]),
              ),
        bottomNavigationBar: isMobile
            ? NavigationBar(
                selectedIndex: _index,
                labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
                onDestinationSelected: _selectTab,
                destinations: const [
                  NavigationDestination(icon: Icon(Icons.home_outlined), selectedIcon: Icon(Icons.home), label: 'Ana sayfa'),
                  NavigationDestination(icon: Icon(Icons.calendar_month_outlined), selectedIcon: Icon(Icons.calendar_month), label: 'Takvim'),
                  NavigationDestination(icon: Icon(Icons.newspaper_outlined), selectedIcon: Icon(Icons.newspaper), label: 'Haberler'),
                  NavigationDestination(icon: Icon(Icons.emoji_events_outlined), selectedIcon: Icon(Icons.emoji_events), label: 'Sonuçlar'),
                  NavigationDestination(icon: Icon(Icons.play_circle_outline_rounded), selectedIcon: Icon(Icons.play_circle_rounded), label: 'Replay'),
                ],
              )
            : null,
      ),
    );
  }
}

/// Masaüstünde sol tarafta duran genişletilmiş gezinme rayı.
/// Mobildeki alt gezinme çubuğuyla aynı beş sekmeyi ve Ayarlar/Hakkında erişimini sunar.
class _DesktopNavigationRail extends StatelessWidget {
  const _DesktopNavigationRail({required this.index, required this.onSelected, required this.onOpenMore, this.compact = false, this.infoCard});

  final int index;
  final ValueChanged<int> onSelected;
  final VoidCallback onOpenMore;

  /// Replay oynatıcı açıkken yalnızca simgeler görünür, içerik genişler.
  final bool compact;

  /// Geniş rayda menü ile Ayarlar arasındaki boşluğu dolduran küçük bilgi kartı.
  final Widget? infoCard;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: compact ? 74 : 256,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (compact)
            Padding(
              padding: const EdgeInsets.only(top: 8, bottom: 16),
              child: Center(
                child: Container(width: 34, height: 30, decoration: BoxDecoration(color: const Color(0xFFE10600), borderRadius: BorderRadius.circular(7)), child: const Icon(Icons.flag_rounded, color: Colors.white, size: 16)),
              ),
            )
          else
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 10, 12, 18),
              child: Row(children: [
                Container(width: 30, height: 26, decoration: BoxDecoration(color: const Color(0xFFE10600), borderRadius: BorderRadius.circular(6)), child: const Icon(Icons.flag_rounded, color: Colors.white, size: 17)),
                const SizedBox(width: 9),
                const Text('F1 TRACKER', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w900, letterSpacing: 1.2)),
              ]),
            ),
          Expanded(
            child: NavigationRail(
              extended: !compact,
              minExtendedWidth: 256,
              selectedIndex: index,
              onDestinationSelected: onSelected,
              labelType: NavigationRailLabelType.none,
              groupAlignment: -1,
              destinations: const [
                NavigationRailDestination(icon: Icon(Icons.home_outlined), selectedIcon: Icon(Icons.home), label: Text('Ana sayfa')),
                NavigationRailDestination(icon: Icon(Icons.calendar_month_outlined), selectedIcon: Icon(Icons.calendar_month), label: Text('Takvim')),
                NavigationRailDestination(icon: Icon(Icons.newspaper_outlined), selectedIcon: Icon(Icons.newspaper), label: Text('Haberler')),
                NavigationRailDestination(icon: Icon(Icons.emoji_events_outlined), selectedIcon: Icon(Icons.emoji_events), label: Text('Sonuçlar')),
                NavigationRailDestination(icon: Icon(Icons.play_circle_outline_rounded), selectedIcon: Icon(Icons.play_circle_rounded), label: Text('Replay')),
              ],
            ),
          ),
          if (!compact && infoCard != null)
            Padding(padding: const EdgeInsets.fromLTRB(12, 8, 12, 8), child: infoCard),
          const Divider(height: 1),
          if (compact)
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 8, 8, 12),
              child: Center(child: IconButton(tooltip: 'Ayarlar', onPressed: onOpenMore, icon: const Icon(Icons.tune_rounded))),
            )
          else
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 8, 8, 12),
              child: ListTile(
                contentPadding: const EdgeInsets.symmetric(horizontal: 12),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                leading: const Icon(Icons.tune_rounded),
                title: const Text('Ayarlar'),
                subtitle: const Text('Tema, hakkında, gizlilik'),
                onTap: onOpenMore,
              ),
            ),
        ],
      ),
    );
  }
}

