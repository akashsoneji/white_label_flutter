import 'package:flutter/material.dart';
import 'package:get/get.dart';

import 'package:crm_app/constants/color.dart';
import 'package:crm_app/widgets/copy_trading_bottom_navigation.dart';
import 'package:crm_app/controllers/copy_trading/copy_trading_hub_controller.dart';

import 'tabs/become_master_tab.dart';
import 'tabs/my_plans_tab.dart';
import '../home/more/copytrading/master_dashboard_screen.dart';
import '../home/more/copytrading/my_copies_screen.dart';
import '../home/more/copytrading/explore_masters_screen.dart';
import '../home/more/copytrading/my_investments_screen.dart';

class CopyTradingMainScreen extends StatefulWidget {
  final int? initialIndex;
  const CopyTradingMainScreen({super.key, this.initialIndex});

  @override
  State<CopyTradingMainScreen> createState() => _CopyTradingMainScreenState();
}

class _CopyTradingMainScreenState extends State<CopyTradingMainScreen> {
  late final CopyTradingHubController _hubController;
  // Created on first build so it starts on the tab chosen after master status loads.
  PageController? _pageController;
  late final Worker _tabWorker;
  late final Worker _statusWorker;
  late final bool _useDefaultTab;
  bool _userPickedTab = false;

  bool get _isMaster =>
      _hubController.masterStatus.value ==
      CopyTradingMasterApplicationStatus.approved;

  int get _maxIndexForCurrentRole => _isMaster ? 4 : 2;

  // Copiers land on Explore; masters keep their Dashboard.
  int get _defaultTabForCurrentRole => _isMaster ? 0 : 1;

  @override
  void initState() {
    super.initState();
    final explicitIndex =
        widget.initialIndex ??
        ((Get.arguments is int) ? (Get.arguments as int) : null);
    _useDefaultTab = explicitIndex == null;
    _hubController = Get.put(CopyTradingHubController());
    _hubController.currentTabIndex.value =
        explicitIndex ?? _defaultTabForCurrentRole;

    // Tap on the bottom nav → controller updates → worker scrolls PageView.
    // The clamp upper bound is read LIVE on every event so the navigation
    // works correctly even when master-status is still resolving at
    // initState time (it used to be captured as a stale `false` here).
    _tabWorker = ever(_hubController.currentTabIndex, (int index) {
      final pageController = _pageController;
      if (pageController == null || !pageController.hasClients) return;
      final maxIndex = _maxIndexForCurrentRole;
      final clamped = index.clamp(0, maxIndex);
      if (clamped != _hubController.currentTabIndex.value) {
        _hubController.currentTabIndex.value = clamped;
        return;
      }
      if (pageController.page?.round() != clamped) {
        pageController.jumpToPage(clamped);
      }
    });

    // When the user's role flips from copier → master (or vice-versa) the
    // tab count changes. If the current index is now out-of-range, snap it
    // back so we never show an empty page.
    _statusWorker = ever(_hubController.masterStatus, (_) {
      if (_useDefaultTab && !_userPickedTab) {
        _hubController.currentTabIndex.value = _defaultTabForCurrentRole;
        return;
      }
      final maxIndex = _maxIndexForCurrentRole;
      final clamped = _hubController.currentTabIndex.value.clamp(0, maxIndex);
      if (clamped != _hubController.currentTabIndex.value) {
        _hubController.currentTabIndex.value = clamped;
      }
    });
  }

  @override
  void dispose() {
    _tabWorker.dispose();
    _statusWorker.dispose();
    _pageController?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Obx(() {
      // While master status loads, the copier tabs (Explore) show straight
      // away; an approved master is switched to Dashboard by _statusWorker.
      final isMaster =
          _hubController.masterStatus.value ==
          CopyTradingMasterApplicationStatus.approved;

      final maxIndex = isMaster ? 4 : 2;
      final activeIndex = _hubController.currentTabIndex.value.clamp(
        0,
        maxIndex,
      );

      final List<Widget> tabs =
          isMaster
              ? [
                KeepAliveWrapper(
                  key: const ValueKey('master_dashboard'),
                  child: MasterDashboardScreen(
                    masterCode: _hubController.masterCode.value,
                  ),
                ),
                const KeepAliveWrapper(
                  key: ValueKey('my_plans'),
                  child: MyPlansTab(),
                ),
                const KeepAliveWrapper(
                  key: ValueKey('my_copies'),
                  child: MyCopiesScreen(),
                ),
                const KeepAliveWrapper(
                  key: ValueKey('explore_masters_master'),
                  child: ExploreMastersScreen(),
                ),
                const KeepAliveWrapper(
                  key: ValueKey('my_investments_master'),
                  child: MyInvestmentsScreen(),
                ),
              ]
              : [
                const KeepAliveWrapper(
                  key: ValueKey('become_master'),
                  child: BecomeMasterTab(),
                ),
                const KeepAliveWrapper(
                  key: ValueKey('explore_masters_copier'),
                  child: ExploreMastersScreen(),
                ),
                const KeepAliveWrapper(
                  key: ValueKey('my_investments_copier'),
                  child: MyInvestmentsScreen(),
                ),
              ];

      return Scaffold(
        backgroundColor: AppColors.tradeBackgroundCenterColor,
        body: SafeArea(
          child: PageView(
            controller:
                _pageController ??= PageController(initialPage: activeIndex),
            onPageChanged: (idx) {
              _hubController.currentTabIndex.value = idx;
            },
            physics: const NeverScrollableScrollPhysics(),
            children: tabs,
          ),
        ),

        // Floating pill navigation — same pattern as TradingMainScreen
        floatingActionButtonLocation: FloatingActionButtonLocation.centerDocked,
        floatingActionButtonAnimator: FloatingActionButtonAnimator.scaling,
        floatingActionButton: CopyTradingBottomNavigation(
          currentIndex: activeIndex,
          onTap: (idx) {
            _userPickedTab = true;
            _hubController.currentTabIndex.value = idx;
          },
          isMaster: isMaster,
        ),
      );
    });
  }
}

class KeepAliveWrapper extends StatefulWidget {
  final Widget child;
  const KeepAliveWrapper({super.key, required this.child});

  @override
  State<KeepAliveWrapper> createState() => _KeepAliveWrapperState();
}

class _KeepAliveWrapperState extends State<KeepAliveWrapper>
    with AutomaticKeepAliveClientMixin {
  @override
  Widget build(BuildContext context) {
    super.build(context);
    return widget.child;
  }

  @override
  bool get wantKeepAlive => true;
}
