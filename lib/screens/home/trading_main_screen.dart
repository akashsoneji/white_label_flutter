import 'package:crm_app/services/notification_service.dart';

import 'iquote_home_screen.dart';
import 'brands/iquote/iquote_market_screen.dart';
import 'brands/iquote/iquote_position_screen.dart';
import 'brands/iquote/iquote_chart_screen.dart';
import 'brands/iquote/view_models/iquote_chart_controller.dart';
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:crm_app/constants/color.dart';
import 'package:crm_app/constants/text_styles.dart';
import 'package:crm_app/services/language_service.dart';
import 'package:crm_app/utils/rtl_wrapper.dart';
import 'package:crm_app/widgets/exit_confirmation_wrapper.dart';
import '../../widgets/trading_bottom_navigation.dart';
import 'instruments_screen.dart';
import 'chart_screen.dart';
import 'more/more_screen.dart';
import 'trade_screen.dart';
import 'dashboard_screen.dart';
import 'package:crm_app/screens/trading/view_models/instruments_controller.dart';
import 'package:crm_app/screens/trading/view_models/trading_controller.dart';
import 'package:crm_app/screens/trading/view_models/dashboard_controller.dart';
import 'package:crm_app/screens/wallet/view_models/wallet_controller.dart';
import 'package:crm_app/screens/trading/view_models/banner_controller.dart';
import 'package:crm_app/screens/more/view_models/more_controller.dart';
import 'package:crm_app/flavor_config.dart';
import 'package:crm_app/brand_switcher.dart';
import '../../services/one_click_trading_service.dart';
import '../../services/app_status/app_status_service.dart';
import 'package:crm_app/services/symbol_selection_service.dart';
import 'package:crm_app/routes/app_pages.dart';
import 'package:crm_app/screens/auth/view_models/auth_controller.dart';

class TradingMainScreen extends StatefulWidget {
  const TradingMainScreen({super.key});

  static void Function(int)? changeTabCallback;

  static void changeTab(int index) {
    if (changeTabCallback != null) {
      changeTabCallback!(index);
    }
  }

  @override
  State<TradingMainScreen> createState() => _TradingMainScreenState();
}

class _TradingMainScreenState extends State<TradingMainScreen> {
  int _currentIndex = 0;
  late List<Widget> _screens;
  late final bool _isVantage;
  late final bool _isSkyrissVantage;
  final SymbolSelectionService _symbolSelectionService = Get.put(
    SymbolSelectionService(),
    permanent: true,
  );

  // Get the instruments controller
  final InstrumentsController instrumentsController =
      Get.find<InstrumentsController>();

  // Chart is now shown in tab, no longer pushed as full screen route

  void _switchToTradeTab(int tabIndex) {
    final isIquote = FlavorConfig.usesIquoteUi();
    final tradeIndex = isIquote ? 2 : (_isVantage ? 2 : 2);
    _onTabChanged(tradeIndex);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (Get.isRegistered<TradingController>()) {
        final tradingController = Get.find<TradingController>();
        tradingController.setSelectedTab(tabIndex);
      }
    });
  }

  void _switchToChartTab(String symbol) {
    try {
      final isIquote = FlavorConfig.usesIquoteUi();
      if (isIquote) {
        _onTabChanged(2); // Charts tab is index 2
        if (Get.isRegistered<IQuoteChartController>()) {
          Get.find<IQuoteChartController>().forceSwitchSymbol(symbol);
        } else {
          Get.put(IQuoteChartController(symbol));
        }
      } else {
        final chartIndex = _isVantage ? 1 : 2;
        _onTabChanged(chartIndex);
        ChartScreen.setSelectedSymbol(symbol);
      }
    } catch (e) {
      print('🚨 TradingMainScreen: Error switching to chart tab: $e');
    }
  }

  @override
  void initState() {
    super.initState();
    TradingMainScreen.changeTabCallback = _onTabChanged;
    _isVantage = FlavorConfig.isVantage();
    _isSkyrissVantage = BrandSwitcher.isSkyriss && _isVantage;
    final isIquote = FlavorConfig.usesIquoteUi();
    if (_isSkyrissVantage) {
      _currentIndex = 3;
    }

    // NOTE: No headless chart pre-warm here. The 5 tabs live in an
    // eager IndexedStack (see build → _screens built in initState), so the
    // visible ChartInAppWebView already starts loading its remote URL at home
    // mount. A headless prewarmer loading the SAME url only doubles the cold
    // network fetch and contends for bandwidth — it cannot get ahead of the
    // synchronous eager mount. So we let the visible WebView warm itself.
    // Still make sure a default symbol is resolved for the chart tab.
    if (!FlavorConfig.instance.useNewChart) {
      final symService = Get.isRegistered<SymbolSelectionService>()
          ? Get.find<SymbolSelectionService>()
          : Get.put(SymbolSelectionService());
      symService.ensureDefault();
    }

    // ✅ FIX: Check for initial tab index from navigation arguments
    // This allows navigating directly to a specific tab (e.g., dashboard at index 3)
    final arguments = Get.arguments;
    if (arguments != null && arguments is int) {
      // If argument is a valid tab index, set it
      final minIndex = _isSkyrissVantage ? 3 : 0;
      final maxIndex = isIquote ? 4 : (_isVantage ? 4 : 4);
      if (arguments >= minIndex && arguments <= maxIndex) {
        _currentIndex = arguments;
        print('TradingMainScreen: Initial tab set to index $arguments');
      }
    }

    if (isIquote) {
      _screens = [
        KeepAliveWrapper(
          child: IquoteHomeScreen(
            onNavigateToTab: _onTabChanged,
            onNavigateToChart: (sym) {
              _symbolSelectionService.setSymbol(sym);
              _switchToChartTab(sym);
            },
          ),
        ), // 0. Home
        KeepAliveWrapper(
          child: IquoteMarketScreen(
            onNavigateToChart: (sym) {
              _symbolSelectionService.setSymbol(sym);
              _switchToChartTab(sym);
            },
          ),
        ), // 1. Markets
        KeepAliveWrapper(
          child: IQuoteChartScreen(onOpenPositions: () => _onTabChanged(3)),
        ), // 2. Charts
        KeepAliveWrapper(
          child: IQuotePositionScreen(
            onNavigateToChart: (sym) {
              _symbolSelectionService.setSymbol(sym);
              _switchToChartTab(sym);
            },
          ),
        ), // 3. Position
        const KeepAliveWrapper(child: MoreScreen()), // 4. Assets
      ];
    } else if (_isVantage) {
      // 5-tab layout:
      //   0: Prices    → InstrumentsScreen (watchlist)
      //   1: Chart     → ChartTabHost (auto-pushes ChartScreen → chart layout)
      //   2: Markets   → TradeScreen
      //   3: Accounts  → DashboardScreen
      //   4: Settings  → MoreScreen
      //
      // The Chart tab pushes a full-screen route on top of the PageView,
      // so the bottom nav is naturally hidden while chart is open —
      // matching the existing watchlist → chart flow.
      _screens = [
        KeepAliveWrapper(
          child: InstrumentsScreen(onNavigateToChart: _switchToChartTab),
        ),
        KeepAliveWrapper(
          child: ChartScreen(
            onNavigateToTrade: (tabIndex) {
              _switchToTradeTab(tabIndex ?? 0);
            },
            onNavigateToTab: (index) {
              _onTabChanged(index);
            },
          ),
        ),
        KeepAliveWrapper(
          child: TradeScreen(onNavigateToChart: _switchToChartTab),
        ),
        KeepAliveWrapper(
          child: DashboardScreen(
            onNavigateToTab: (index) {
              _onTabChanged(index);
            },
          ),
        ),
        const KeepAliveWrapper(child: MoreScreen()),
      ];
    } else {
      // Non-Vantage (5-tab legacy): keep as-is.
      _screens = [
        KeepAliveWrapper(
          child: InstrumentsScreen(onNavigateToChart: _switchToChartTab),
        ),
        KeepAliveWrapper(
          child: ChartScreen(
            onNavigateToTrade: (tabIndex) {
              _switchToTradeTab(tabIndex ?? 0);
            },
            onNavigateToTab: (index) {
              _onTabChanged(index);
            },
          ),
        ),
        KeepAliveWrapper(
          child: TradeScreen(onNavigateToChart: _switchToChartTab),
        ),
        KeepAliveWrapper(
          child: DashboardScreen(
            onNavigateToTab: (index) {
              _onTabChanged(index);
            },
          ),
        ),
        const KeepAliveWrapper(child: MoreScreen()),
      ];
    }

    // ✅ WebSocket connections now auto-start and stay active across all screens
    // No need to manually start/stop on tab changes

    // ✅ Safety net: Ensure one-click trading is enabled by default
    _ensureOneClickTradingEnabled();

    // Ensure app update check runs after the main UI is mounted.
    // This covers the "already logged-in" flow where AuthCheckScreen may navigate
    // away quickly and a dialog can be dismissed by route changes.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      try {
        if (Get.isRegistered<AppStatusService>()) {
          unawaited(Get.find<AppStatusService>().checkAppStatus());
        }
      } catch (_) {}

      try {
        if (Get.isRegistered<BannerController>()) {
          Get.find<BannerController>().fetchBanners();
        }
      } catch (_) {}

      // Trigger background compliance check
      _checkCompliance();

      // Chart WebView is pre-warmed earlier in AuthCheckScreen (before login),
      // so no need to warm it again here.
    });

    // ✅ If initial tab is dashboard, refresh accounts
    final dashboardIndex = _isVantage ? 3 : 3;
    if (_currentIndex == dashboardIndex) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        try {
          if (Get.isRegistered<DashboardController>()) {
            final dashboardController = Get.find<DashboardController>();
            // force:false so the 1500ms throttle skips this fetch when login
            // (forceCheckMT5Accounts) or the controller's onInit just fetched
            // the accounts — avoids a duplicate user/mt5accounts/get on the
            // first Vantage home load.
            dashboardController.refreshMT5Accounts();
            dashboardController.unsubscribeAndResubscribe();
          }
        } catch (e) {
          print('Error refreshing dashboard on initial load: $e');
        }
      });
    }

    // Process any pending notification redirection now that the main screen is fully loaded
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (Get.isRegistered<NotificationService>()) {
        Get.find<NotificationService>().processPendingNotification();
      }
    });
  }

  @override
  void dispose() {
    if (TradingMainScreen.changeTabCallback == _onTabChanged) {
      TradingMainScreen.changeTabCallback = null;
    }

    super.dispose();
  }

  // Ensure one-click trading is enabled (safety net)
  Future<void> _ensureOneClickTradingEnabled() async {
    try {
      final isEnabled =
          await OneClickTradingService.instance.isOneClickTradingEnabled();
      if (!isEnabled) {
        await OneClickTradingService.instance.setOneClickTradingEnabled(true);
        print('TradingMainScreen: One-click trading enabled by default');
      }
    } catch (e) {
      print(
        'TradingMainScreen: Error ensuring one-click trading is enabled: $e',
      );
    }
  }

  // Handle tab changes and manage WebSocket connections
  void _onTabChanged(int index) {
    if (_isSkyrissVantage && (index < 3 || index > 4)) return;
    if (_currentIndex == index) return;

    final int previousIndex = _currentIndex;

    setState(() {
      _currentIndex = index;
    });

    final isIquote = FlavorConfig.usesIquoteUi();
    final tradeIndex = isIquote ? -1 : (_isVantage ? 2 : 2);
    final dashboardIndex = isIquote ? 0 : (_isVantage ? 3 : 3);
    final moreIndex = isIquote ? 4 : (_isVantage ? 4 : 4);

    // like other tabs, so we no longer push a new route on top.

    // Reset to Market tab when switching to Trade screen via bottom navigation
    if (index == tradeIndex && previousIndex != tradeIndex) {
      // User manually switched to Trade screen from another screen via bottom nav
      // Reset to Market tab (default behavior)
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (Get.isRegistered<TradingController>()) {
          final tradingController = Get.find<TradingController>();
          tradingController.setSelectedTab(0); // Reset to Market tab (index 0)
        }
      });
    }
    // If previousIndex == 2, we're already on Trade screen, so don't override the tab

    // Dashboard tab: avoid force refresh on every switch (reduces API/WS churn).
    if (index == dashboardIndex) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        try {
          if (Get.isRegistered<AppStatusService>()) {
            unawaited(Get.find<AppStatusService>().checkAppStatus());
          }
        } catch (e) {
          print('Error checking app status on dashboard tab: $e');
        }
        // Accounts tab shows the wallet balance chip — refresh it on every
        // visit so it reflects deposits/transfers made elsewhere.
        final walletCtrl = Get.isRegistered<WalletController>()
            ? Get.find<WalletController>()
            : Get.put(WalletController());
        unawaited(walletCtrl.fetchWalletData());
      });
    }

    // Refresh More screen data when More tab is tapped
    if (index == moreIndex) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        try {
          if (Get.isRegistered<MoreController>()) {
            Get.find<MoreController>().loadMoreScreenData();
          }
        } catch (e) {
          print('Error refreshing More screen data: $e');
        }
      });
    }

    // ✅ REMOVED: Don't stop/start WebSockets on screen change
    // All WebSocket connections (market watch, open positions, pending orders, account)
    // should remain active across all screens for instant data availability
  }

  // ✅ REMOVED: WebSocket management methods no longer needed
  // All WebSocket connections stay active across all screens

  @override
  Widget build(BuildContext context) {
    final isIquote = FlavorConfig.usesIquoteUi();
    // With the floating glass bar the pages draw behind it; Scaffold then
    // reports the bar height as MediaQuery padding.bottom to the pages.
    final usesGlassBar = TradingBottomNavigation.usesLiquidGlass;
    return ExitConfirmationWrapper(
      forceExitDialog: true,
      child: RTLWrapper(
        child: Scaffold(
          extendBody: usesGlassBar,
          backgroundColor:
              isIquote
                  ? AppColors.background
                  : AppColors.tradeBackgroundCenterColor,
          body: SafeArea(
            bottom: !usesGlassBar,
            child: IndexedStack(
              index: _currentIndex,
              children: _screens,
            ),
          ),
          bottomNavigationBar:
              (isIquote || _isVantage)
                  ? TradingBottomNavigation(
                    currentIndex: _currentIndex,
                    onTap: (index) {
                      _onTabChanged(index);
                    },
                  )
                  : null,
          floatingActionButtonLocation:
              (isIquote || _isVantage)
                  ? null
                  : FloatingActionButtonLocation.centerDocked,
          floatingActionButtonAnimator:
              (isIquote || _isVantage)
                  ? null
                  : FloatingActionButtonAnimator.scaling,
          floatingActionButton:
              (isIquote || _isVantage)
                  ? null
                  : TradingBottomNavigation(
                    currentIndex: _currentIndex,
                    onTap: (index) {
                      _onTabChanged(index);
                    },
                  ),
        ),
      ),
    );
  }

  Future<void> _checkCompliance() async {
    // Server flags decide whether the regulation questionnaire is required.
    try {
      if (!Get.isRegistered<AuthController>()) return;
      final authController = Get.find<AuthController>();

      final profile = await authController.getProfile();
      if (profile != null) {
        if (profile.data.user.mustSubmitRegulation) {
          Get.toNamed(AppPages.COMPLIANCE_WIZARD);
        }
      }
    } catch (e) {
      print('TradingMainScreen: Compliance check failed: $e');
    }
  }
}

// Placeholder screen for other trading sections
class PlaceholderScreen extends StatelessWidget {
  final String title;

  const PlaceholderScreen({super.key, required this.title});

  @override
  Widget build(BuildContext context) {
    return RTLWrapper(
      child: Scaffold(
        backgroundColor: AppColors.backgroundLight,
        body: SafeArea(
          child: Center(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(Icons.construction, size: 64.h, color: AppColors.textGrey),
                SizedBox(height: 16.h),
                Text(
                  title,
                  style: AppTextStyles.heading.copyWith(
                    fontSize: 20.sp,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                SizedBox(height: 8.h),
                Text(
                  TranslationUtils.tr('common_coming_soon'),
                  style: AppTextStyles.subheading.copyWith(
                    color: AppColors.textGrey,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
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
