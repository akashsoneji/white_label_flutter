import 'package:crm_app/routes/app_pages.dart';
import 'package:crm_app/constants/text_styles.dart';
import 'package:crm_app/models/pmam_model.dart';
import 'package:crm_app/screens/wallet/view_models/wallet_controller.dart';
import 'package:crm_app/widgets/custom_toast.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:get/get.dart';
import 'package:fl_chart/fl_chart.dart';

import '../../../../constants/color.dart';
import '../../../../services/pmam_service.dart';
import '../../../../controllers/pmam/pmam_controller.dart';
import '../../../../widgets/app_select_field.dart';
import '../../../../widgets/common_loading_widget.dart';
import '../../../../widgets/app_svg_back_button.dart';
import 'package:crm_app/services/language_service.dart';

class PmamFundManagerViewScreen extends StatefulWidget {
  const PmamFundManagerViewScreen({super.key});

  @override
  State<PmamFundManagerViewScreen> createState() =>
      _PmamFundManagerViewScreenState();
}

/// Disposes [controller] when the sheet is really unmounted. The sheet
/// future completes on pop, while the exit animation still rebuilds the
/// TextField, so disposing in `whenComplete` crashes.
class _SheetControllerOwner extends StatefulWidget {
  const _SheetControllerOwner({required this.controller, required this.child});

  final TextEditingController controller;
  final Widget child;

  @override
  State<_SheetControllerOwner> createState() => _SheetControllerOwnerState();
}

class _SheetControllerOwnerState extends State<_SheetControllerOwner> {
  @override
  void dispose() {
    widget.controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

class _PmamFundManagerViewScreenState extends State<PmamFundManagerViewScreen> {
  String _managerCode = '';
  late PmamController _ctrl;

  bool _loadingProfile = true;
  bool _loadingTrades = false;
  bool _loadingOpen = false;

  /// Friendly text when `managers/{code}` fails ("Manager not found", ...).
  String _profileError = '';

  /// Set when the plan's trades / open positions call fails ("Plan not found").
  String _planError = '';

  Map<String, dynamic> _profile = {};
  List<Map<String, dynamic>> _plans = [];
  Map<String, dynamic>? _selectedPlan;

  List<Map<String, dynamic>> _trades = [];
  List<Map<String, dynamic>> _openPositions = [];

  /// Plan picked from an Explore search suggestion; preselected on load.
  int? _initialPlanId;

  bool _showAllOpenPositions = false;
  bool _showAllTrades = false;

  /// Selected Performance chip: 1W / 1M / 3M / 6M / 1Y / All.
  String _chartRange = '1M';

  @override
  void initState() {
    super.initState();
    final args = Get.arguments;
    if (args is String) {
      _managerCode = args;
    } else if (args is Map && args['manager_code'] is String) {
      _managerCode = args['manager_code'] as String;
      _initialPlanId = int.tryParse('${args['plan_id'] ?? ''}');
    }
    if (Get.isRegistered<PmamController>()) {
      _ctrl = Get.find<PmamController>();
    } else {
      _ctrl = Get.put(PmamController());
    }
    WidgetsBinding.instance.addPostFrameCallback((_) => _loadProfile());
  }

  Future<void> _loadProfile() async {
    if (_managerCode.isEmpty) {
      setState(() => _loadingProfile = false);
      return;
    }
    setState(() {
      _loadingProfile = true;
      _profileError = '';
    });
    try {
      // Doc flow: the profile always refreshes enrollments + eligible accounts
      // so "Invest now" vs "My investment" reflects the latest status.
      Future.wait([_ctrl.loadEnrollments(), _ctrl.loadEligibleAccounts()]).then(
        (_) {
          if (mounted) setState(() {});
        },
      );
      final resp = await PmamService.getManagerProfile(_managerCode);
      if (!resp.success) {
        _profile = {};
        _profileError = PmamController.friendlyError(
          resp.message,
          TranslationUtils.tr('pmam_fund_manager_view_manager_not_found'),
        );
      } else if (resp.data is Map) {
        final root = Map<String, dynamic>.from(resp.data as Map);
        final data =
            (root['data'] is Map)
                ? Map<String, dynamic>.from(root['data'] as Map)
                : <String, dynamic>{};
        _profile = data;
        final plansRaw = data['plans'];
        _plans =
            (plansRaw is List)
                ? plansRaw
                    .whereType<Map>()
                    .map((e) => Map<String, dynamic>.from(e))
                    .toList()
                : <Map<String, dynamic>>[];
        _selectedPlan =
            _plans.firstWhereOrNull(
              (p) => int.tryParse('${p['id']}') == _initialPlanId,
            ) ??
            (_plans.isNotEmpty ? _plans.first : null);
        if (_selectedPlan != null) {
          _loadPlanData(_selectedPlan!);
        }
      }
    } catch (_) {
      _profile = {};
      _profileError = TranslationUtils.tr(
        'pmam_fund_manager_view_manager_not_found',
      );
    } finally {
      if (mounted) setState(() => _loadingProfile = false);
    }
  }

  Future<void> _loadPlanData(Map<String, dynamic> plan) async {
    final planId = int.tryParse(plan['id'].toString()) ?? 0;
    if (planId == 0) return;
    setState(() {
      _loadingOpen = true;
      _loadingTrades = true;
      _openPositions = [];
      _trades = [];
      _planError = '';
    });
    try {
      final results = await Future.wait([
        PmamService.getManagerOpenPositions(
          managerCode: _managerCode,
          planId: planId,
        ),
        PmamService.getManagerTradesPublic(
          managerCode: _managerCode,
          planId: planId,
        ),
      ]);

      final openResp = results[0];
      final tradesFailed = results[1];
      final failed =
          !openResp.success
              ? openResp
              : (!tradesFailed.success ? tradesFailed : null);
      if (failed != null) {
        _planError = PmamController.friendlyError(
          failed.message,
          TranslationUtils.tr('pmam_failed_to_load_plans'),
        );
      }
      if (openResp.success && openResp.data is Map) {
        final root = Map<String, dynamic>.from(openResp.data as Map);
        final data = root['data'];
        if (data is List) {
          _openPositions =
              data
                  .whereType<Map>()
                  .map((e) => Map<String, dynamic>.from(e))
                  .toList();
        }
      }

      final tradesResp = results[1];
      if (tradesResp.success && tradesResp.data is Map) {
        final root = Map<String, dynamic>.from(tradesResp.data as Map);
        final data = root['data'];
        if (data is Map) {
          final rows = data['trades'];
          if (rows is List) {
            _trades =
                rows
                    .whereType<Map>()
                    .map((e) => Map<String, dynamic>.from(e))
                    .toList();
          }
        } else if (data is List) {
          _trades =
              data
                  .whereType<Map>()
                  .map((e) => Map<String, dynamic>.from(e))
                  .toList();
        }
      }
    } catch (_) {
      _planError = TranslationUtils.tr('pmam_failed_to_load_plans');
    } finally {
      if (mounted) {
        setState(() {
          _loadingOpen = false;
          _loadingTrades = false;
        });
      }
    }
  }

  /// True when the user has a pending/active enrollment with this manager
  /// (doc 2.2), or the profile itself says so.
  bool get _hasInvestment {
    if (_profile['is_enrolled'] == true) return true;
    return _ctrl.enrollments.any((e) {
      final status = (e['status'] ?? '').toString();
      return e['manager_code']?.toString() == _managerCode &&
          (status == 'pending' || status == 'active');
    });
  }

  String get _initials {
    final name = (_profile['manager_name'] ?? '').toString().trim();
    if (name.isEmpty) return '?';
    final parts = name.split(RegExp(r'\s+'));
    if (parts.length == 1) return parts.first.substring(0, 1).toUpperCase();
    return (parts.first.substring(0, 1) + parts.last.substring(0, 1))
        .toUpperCase();
  }

  double _num(dynamic v) =>
      v is num ? v.toDouble() : double.tryParse(v?.toString() ?? '') ?? 0;

  String _money(double v) {
    final val = v.abs();
    final prefix = v < 0 ? '-\$' : '\$';
    if (val >= 1000000) return '$prefix${(val / 1000000).toStringAsFixed(2)}M';
    if (val >= 1000) return '$prefix${(val / 1000).toStringAsFixed(2)}K';
    return '$prefix${val.toStringAsFixed(2)}';
  }

  /// Success path of the Invest drawer: server message (+ add-on receipt when
  /// `data.purchase` is a map), wallet refresh, and the enrolled badge.
  void _onJoined(PmamJoinResult result) {
    final purchase = result.purchase;
    var message = result.message;
    if (purchase != null) {
      message +=
          '\n${TranslationUtils.trArgs('pmam_addon_purchased', {'name': (purchase['option_name'] ?? '').toString(), 'amount': _num(purchase['amount']).toStringAsFixed(2), 'wallet': _num(purchase['wallet_balance_after']).toStringAsFixed(2)})}';
      if (Get.isRegistered<WalletController>()) {
        Get.find<WalletController>().fetchWalletData();
      }
    }
    CustomToastService.showSuccess(message: message);
    if (mounted) setState(() {});
  }

  void _showInvestSheet(BuildContext btnCtx) {
    if (_selectedPlan == null) {
      Get.snackbar(
        TranslationUtils.tr('general_not_available'),
        TranslationUtils.tr('pmam_no_active_plans_to_invest'),
        backgroundColor: AppColors.warning,
        colorText: AppColors.pureWhite,
      );
      return;
    }
    Map<String, dynamic>? selectedAccount;
    Map<String, dynamic> sheetPlan = _selectedPlan!;
    bool accountsLoading = true;
    bool firstLoadTriggered = false;
    bool submitting = false;
    bool sheetOpen = true;
    PmamPurchaseOptions addons = PmamPurchaseOptions.none;
    int selectedAddonId = 0; // 0 = no add-on
    double? serverShortage;
    final amountCtrl = TextEditingController();
    late StateSetter setSheetState;

    void updateSheet(VoidCallback fn) {
      if (sheetOpen) setSheetState(fn);
    }

    void selectAccount(Map<String, dynamic>? acc) {
      selectedAccount = acc;
      amountCtrl.text =
          acc == null ? '' : _num(acc['available_balance']).toStringAsFixed(2);
    }

    // Doc flow: eligible accounts + purchase options on every drawer open.
    Future<void> loadSheetData(int pId) async {
      updateSheet(() => accountsLoading = true);
      final accountsFuture = _ctrl.loadEligibleAccounts(pId);
      final fresh = await _ctrl.loadPurchaseOptions();
      await accountsFuture;
      updateSheet(() {
        addons = fresh;
        if (!fresh.options.any((o) => o.id == selectedAddonId)) {
          selectedAddonId = 0;
        }
        if (_ctrl.eligibleAccounts.length == 1) {
          selectAccount(_ctrl.eligibleAccounts.first);
        }
        accountsLoading = false;
      });
    }

    final labelStyle = AppTextStyles.bodyText.copyWith(
      fontSize: 13.sp,
      fontWeight: FontWeight.w600,
      color: AppColors.textPrimary,
    );
    final hintStyle = AppTextStyles.bodyText.copyWith(
      fontSize: 11.sp,
      color: AppColors.textGrey,
    );

    showModalBottomSheet(
      context: btnCtx,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder:
          (ctx) => _SheetControllerOwner(
            controller: amountCtrl,
            child: StatefulBuilder(
              builder: (ctx, setState) {
                setSheetState = setState;

                final planId = int.tryParse(sheetPlan['id'].toString()) ?? 0;
                if (!firstLoadTriggered && planId > 0) {
                  firstLoadTriggered = true;
                  WidgetsBinding.instance.addPostFrameCallback(
                    (_) => loadSheetData(planId),
                  );
                }

                final double commission = _num(
                  sheetPlan['commission_percentage'],
                );
                final double minInvest = _num(sheetPlan['minimum_investment']);
                final double minAllowed = minInvest < 1 ? 1 : minInvest;
                final String planName =
                    (sheetPlan['plan_name'] ?? 'Plan').toString();

                final double available = _num(
                  selectedAccount?['available_balance'],
                );
                final String amountText = amountCtrl.text.trim();
                final double amount = double.tryParse(amountText) ?? 0;

                String? amountError;
                if (selectedAccount != null) {
                  if (available < minAllowed) {
                    amountError = TranslationUtils.tr(
                      'pmam_fund_manager_view_insufficient_balance_for_this_plan',
                    );
                  } else if (amountText.isNotEmpty && amount < minAllowed) {
                    amountError = TranslationUtils.trArgs(
                      'pmam_amount_below_minimum',
                      {'amount': minAllowed.toStringAsFixed(2)},
                    );
                  } else if (amount > available) {
                    amountError = TranslationUtils.tr(
                      'pmam_amount_above_available',
                    );
                  }
                }

                final PmamPurchaseOption? addon = addons.options
                    .firstWhereOrNull((o) => o.id == selectedAddonId);
                final double localShortage =
                    addon == null ? 0 : addon.feeInUsd - addons.walletBalance;
                final double shortage =
                    serverShortage ?? (localShortage > 0 ? localShortage : 0);

                final bool canInvest =
                    selectedAccount != null &&
                    !submitting &&
                    amountText.isNotEmpty &&
                    amountError == null &&
                    shortage <= 0;

                Future<void> submit() async {
                  updateSheet(() => submitting = true);
                  final result = await _ctrl.requestJoin(
                    planId: planId,
                    accountId: int.tryParse('${selectedAccount!['id']}') ?? 0,
                    amount: amount,
                    purchaseOptionId: addon?.id,
                  );
                  if (result.ok) {
                    if (sheetOpen) Navigator.pop(ctx);
                    _onJoined(result);
                    return;
                  }
                  if (result.shortage != null) {
                    updateSheet(() {
                      submitting = false;
                      serverShortage = result.shortage;
                    });
                    return;
                  }
                  CustomToastService.showError(message: result.message);
                  // A stale or switched-off add-on is a 422 too: refresh the list.
                  final fresh = await _ctrl.loadPurchaseOptions();
                  updateSheet(() {
                    submitting = false;
                    addons = fresh;
                    if (!fresh.options.any((o) => o.id == selectedAddonId)) {
                      selectedAddonId = 0;
                    }
                  });
                }

                return Padding(
                  padding: EdgeInsets.only(
                    bottom: MediaQuery.of(ctx).viewInsets.bottom,
                  ),
                  child: Container(
                    width: double.infinity,
                    constraints: BoxConstraints(
                      maxHeight: MediaQuery.sizeOf(ctx).height * 0.9,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.card,
                      borderRadius: BorderRadius.vertical(
                        top: Radius.circular(20.r),
                      ),
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        // ── Header ──
                        Padding(
                          padding: EdgeInsetsDirectional.fromSTEB(
                            20.w,
                            16.h,
                            12.w,
                            12.h,
                          ),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text(
                                TranslationUtils.tr(
                                  'pmam_fund_manager_view_invest_in_plan',
                                ),
                                style: AppTextStyles.bodyText.copyWith(
                                  fontSize: 18.sp,
                                  fontWeight: FontWeight.w800,
                                  color: AppColors.textPrimary,
                                ),
                              ),
                              IconButton(
                                onPressed: () => Navigator.pop(ctx),
                                icon: Icon(
                                  Icons.close,
                                  size: 22.sp,
                                  color: AppColors.textGrey,
                                ),
                                padding: EdgeInsets.zero,
                                constraints: const BoxConstraints(),
                              ),
                            ],
                          ),
                        ),
                        Divider(height: 1, color: AppColors.border),

                        // ── Body ──
                        Flexible(
                          child: SingleChildScrollView(
                            padding: EdgeInsets.fromLTRB(20.w, 20.h, 20.w, 0),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                // ── Select Plan ──
                                Text(
                                  TranslationUtils.tr(
                                    'pmam_fund_manager_view_select_plan',
                                  ),
                                  style: labelStyle,
                                ),
                                SizedBox(height: 8.h),
                                if (_plans.length > 1)
                                  AppSelectField<Map<String, dynamic>>(
                                    value: sheetPlan,
                                    hint: TranslationUtils.tr(
                                      'pmam_select_a_plan',
                                    ),
                                    sheetTitle: TranslationUtils.tr(
                                      'pmam_fund_manager_view_select_plan',
                                    ),
                                    backgroundColor: AppColors.card,
                                    valueEquals:
                                        (a, b) =>
                                            a['id'].toString() ==
                                            b['id'].toString(),
                                    options:
                                        _plans.map((p) {
                                          final pName =
                                              (p['plan_name'] ?? 'Plan')
                                                  .toString();
                                          final pComm = _num(
                                            p['commission_percentage'],
                                          );
                                          return AppSelectOption<
                                            Map<String, dynamic>
                                          >(
                                            value: p,
                                            title:
                                                '$pName - ${pComm.toStringAsFixed(2)}% ${TranslationUtils.tr('general_commission')}',
                                          );
                                        }).toList(),
                                    onChanged: (val) {
                                      if (val == null) return;
                                      updateSheet(() {
                                        sheetPlan = val;
                                        selectAccount(null);
                                      });
                                      final newPlanId =
                                          int.tryParse(val['id'].toString()) ??
                                          0;
                                      if (newPlanId > 0)
                                        loadSheetData(newPlanId);
                                    },
                                  )
                                else
                                  Container(
                                    width: double.infinity,
                                    padding: EdgeInsets.symmetric(
                                      horizontal: 14.w,
                                      vertical: 13.h,
                                    ),
                                    decoration: BoxDecoration(
                                      borderRadius: BorderRadius.circular(10.r),
                                      border: Border.all(
                                        color: AppColors.border,
                                      ),
                                      color: AppColors.textFieldBg,
                                    ),
                                    child: Text(
                                      '$planName - ${commission.toStringAsFixed(2)}% ${TranslationUtils.tr('general_commission')}',
                                      style: AppTextStyles.bodyText.copyWith(
                                        fontSize: 13.sp,
                                        fontWeight: FontWeight.w500,
                                        color: AppColors.textPrimary,
                                      ),
                                    ),
                                  ),
                                SizedBox(height: 6.h),
                                Text(
                                  '${TranslationUtils.tr('pmam_manager_detail_screen_min_investment')} \$${minInvest.toStringAsFixed(2)}',
                                  style: hintStyle,
                                ),
                                SizedBox(height: 20.h),

                                // ── Trading Account ──
                                Text(
                                  TranslationUtils.tr(
                                    'copy_trading_edit_plan_trading_account',
                                  ),
                                  style: labelStyle,
                                ),
                                SizedBox(height: 8.h),
                                if (accountsLoading)
                                  Center(
                                    child: Padding(
                                      padding: EdgeInsets.all(12.h),
                                      child: CommonLoadingWidget(
                                        size: 22,
                                        color: AppColors.primary,
                                      ),
                                    ),
                                  )
                                else if (_ctrl.eligibleAccounts.isEmpty) ...[
                                  _sheetNotice(
                                    TranslationUtils.tr(
                                      'pmam_no_eligible_investor_account',
                                    ),
                                    AppColors.textGrey,
                                  ),
                                  SizedBox(height: 12.h),
                                  // No live account to invest from: close the sheet
                                  // and open the live-account picker. Reopening
                                  // Invest Now reloads the eligible accounts.
                                  ElevatedButton.icon(
                                    onPressed: () {
                                      Navigator.pop(ctx);
                                      Get.toNamed(AppPages.CHOOSE_ACCOUNT);
                                    },
                                    icon: Icon(
                                      Icons.add_rounded,
                                      size: 18.sp,
                                      color: AppColors.onColoredBackground,
                                    ),
                                    label: Text(
                                      TranslationUtils.tr(
                                        'create_account_create_button',
                                      ),
                                      style: AppTextStyles.bodyText.copyWith(
                                        fontSize: 14.sp,
                                        fontWeight: FontWeight.w700,
                                        color: AppColors.onColoredBackground,
                                      ),
                                    ),
                                    style: ElevatedButton.styleFrom(
                                      backgroundColor: AppColors.brandPrimary,
                                      elevation: 0,
                                      minimumSize: Size(double.infinity, 46.h),
                                      shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(
                                          10.r,
                                        ),
                                      ),
                                    ),
                                  ),
                                ] else
                                  AppSelectField<Map<String, dynamic>>(
                                    value: selectedAccount,
                                    hint: TranslationUtils.tr(
                                      'create_account_select_account',
                                    ),
                                    sheetTitle: TranslationUtils.tr(
                                      'pmam_manager_detail_screen_select_trading_account',
                                    ),
                                    backgroundColor: AppColors.card,
                                    valueEquals:
                                        (a, b) =>
                                            a['id'].toString() ==
                                            b['id'].toString(),
                                    options:
                                        _ctrl.eligibleAccounts.map((acc) {
                                          final no =
                                              acc['meta_account_number']
                                                  ?.toString() ??
                                              '-';
                                          final avail = _num(
                                            acc['available_balance'],
                                          );
                                          return AppSelectOption<
                                            Map<String, dynamic>
                                          >(
                                            value: acc,
                                            title: no,
                                            subtitle:
                                                '${TranslationUtils.tr('ibm_available')}: \$${avail.toStringAsFixed(2)}',
                                          );
                                        }).toList(),
                                    onChanged:
                                        (val) => updateSheet(
                                          () => selectAccount(val),
                                        ),
                                  ),

                                // ── Amount ──
                                if (selectedAccount != null) ...[
                                  SizedBox(height: 16.h),
                                  Text(
                                    TranslationUtils.tr(
                                      'pmam_investment_amount',
                                    ),
                                    style: labelStyle,
                                  ),
                                  SizedBox(height: 8.h),
                                  TextField(
                                    controller: amountCtrl,
                                    keyboardType:
                                        const TextInputType.numberWithOptions(
                                          decimal: true,
                                        ),
                                    inputFormatters: [
                                      FilteringTextInputFormatter.allow(
                                        RegExp(r'^\d*\.?\d{0,2}'),
                                      ),
                                    ],
                                    onChanged: (_) => updateSheet(() {}),
                                    style: AppTextStyles.bodyText.copyWith(
                                      fontSize: 14.sp,
                                      color: AppColors.textPrimary,
                                    ),
                                    decoration: InputDecoration(
                                      isDense: true,
                                      prefixText: '\$ ',
                                      errorText: amountError,
                                      errorMaxLines: 2,
                                      contentPadding: EdgeInsets.symmetric(
                                        horizontal: 14.w,
                                        vertical: 12.h,
                                      ),
                                      enabledBorder: OutlineInputBorder(
                                        borderRadius: BorderRadius.circular(
                                          10.r,
                                        ),
                                        borderSide: BorderSide(
                                          color: AppColors.border,
                                        ),
                                      ),
                                      focusedBorder: OutlineInputBorder(
                                        borderRadius: BorderRadius.circular(
                                          10.r,
                                        ),
                                        borderSide: BorderSide(
                                          color: AppColors.primary,
                                        ),
                                      ),
                                      errorBorder: OutlineInputBorder(
                                        borderRadius: BorderRadius.circular(
                                          10.r,
                                        ),
                                        borderSide: BorderSide(
                                          color: AppColors.error,
                                        ),
                                      ),
                                      focusedErrorBorder: OutlineInputBorder(
                                        borderRadius: BorderRadius.circular(
                                          10.r,
                                        ),
                                        borderSide: BorderSide(
                                          color: AppColors.error,
                                        ),
                                      ),
                                    ),
                                  ),
                                  SizedBox(height: 4.h),
                                  Text(
                                    '${TranslationUtils.tr('ibm_available')}: \$${available.toStringAsFixed(2)}',
                                    style: hintStyle,
                                  ),
                                ],

                                // ── Add-on (only when the server enables it) ──
                                if (addons.isAvailable) ...[
                                  SizedBox(height: 16.h),
                                  Text(
                                    TranslationUtils.tr('pmam_addon_label'),
                                    style: labelStyle,
                                  ),
                                  SizedBox(height: 8.h),
                                  AppSelectField<int>(
                                    value: selectedAddonId,
                                    hint: TranslationUtils.tr(
                                      'pmam_addon_none',
                                    ),
                                    sheetTitle: TranslationUtils.tr(
                                      'pmam_addon_label',
                                    ),
                                    backgroundColor: AppColors.card,
                                    valueEquals: (a, b) => a == b,
                                    options: [
                                      AppSelectOption<int>(
                                        value: 0,
                                        title: TranslationUtils.tr(
                                          'pmam_addon_none',
                                        ),
                                      ),
                                      ...addons.options.map(
                                        (o) => AppSelectOption<int>(
                                          value: o.id,
                                          title:
                                              '${o.name} — \$${o.feeInUsd.toStringAsFixed(2)}',
                                          subtitle:
                                              o.description.isEmpty
                                                  ? null
                                                  : o.description,
                                        ),
                                      ),
                                    ],
                                    onChanged:
                                        (val) => updateSheet(() {
                                          selectedAddonId = val ?? 0;
                                          serverShortage = null;
                                        }),
                                  ),
                                  SizedBox(height: 4.h),
                                  Text(
                                    TranslationUtils.trArgs(
                                      'pmam_wallet_balance',
                                      {
                                        'amount': addons.walletBalance
                                            .toStringAsFixed(2),
                                      },
                                    ),
                                    style: hintStyle,
                                  ),
                                ],

                                // ── Wallet shortage (local check or server 422) ──
                                if (shortage > 0) ...[
                                  SizedBox(height: 10.h),
                                  _sheetNotice(
                                    TranslationUtils.trArgs(
                                      'pmam_wallet_shortage',
                                      {'amount': shortage.toStringAsFixed(2)},
                                    ),
                                    AppColors.error,
                                    action: TextButton(
                                      onPressed: () {
                                        Navigator.pop(ctx);
                                        Get.toNamed(AppPages.WALLET);
                                      },
                                      child: Text(
                                        TranslationUtils.tr(
                                          'pmam_deposit_to_wallet',
                                        ),
                                        style: AppTextStyles.bodyText.copyWith(
                                          fontSize: 12.sp,
                                          fontWeight: FontWeight.w700,
                                          color: AppColors.primary,
                                        ),
                                      ),
                                    ),
                                  ),
                                ],
                                SizedBox(height: 20.h),

                                // ── Summary card ──
                                if (selectedAccount != null)
                                  Container(
                                    width: double.infinity,
                                    decoration: BoxDecoration(
                                      borderRadius: BorderRadius.circular(10.r),
                                      border: Border.all(
                                        color: AppColors.border,
                                      ),
                                    ),
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        _summaryRow(
                                          TranslationUtils.tr(
                                            'pmam_plan_label',
                                          ),
                                          planName,
                                          isFirst: true,
                                        ),
                                        _summaryDivider(),
                                        _summaryRow(
                                          TranslationUtils.tr(
                                            'general_commission',
                                          ),
                                          '${commission.toStringAsFixed(2)}%',
                                        ),
                                        _summaryDivider(),
                                        _summaryRow(
                                          TranslationUtils.tr(
                                            'pmam_investment_amount',
                                          ),
                                          '\$${amount.toStringAsFixed(2)}',
                                          isLast: addon == null,
                                        ),
                                        if (addon != null) ...[
                                          _summaryDivider(),
                                          _summaryRow(
                                            TranslationUtils.tr(
                                              'pmam_addon_label',
                                            ),
                                            '${addon.name} — \$${addon.feeInUsd.toStringAsFixed(2)}',
                                            isLast: true,
                                          ),
                                        ],
                                      ],
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ),

                        SizedBox(height: 20.h),
                        Divider(height: 1, color: AppColors.border),

                        // ── Bottom buttons ──
                        SafeArea(
                          child: Padding(
                            padding: EdgeInsets.symmetric(
                              horizontal: 20.w,
                              vertical: 16.h,
                            ),
                            child: Row(
                              children: [
                                Expanded(
                                  child: OutlinedButton(
                                    onPressed: () => Navigator.pop(ctx),
                                    style: OutlinedButton.styleFrom(
                                      side: BorderSide(color: AppColors.border),
                                      shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(
                                          10.r,
                                        ),
                                      ),
                                      padding: EdgeInsets.symmetric(
                                        vertical: 13.h,
                                      ),
                                    ),
                                    child: Text(
                                      TranslationUtils.tr(
                                        'account_management_cancel',
                                      ),
                                      style: AppTextStyles.bodyText.copyWith(
                                        color: AppColors.textPrimary,
                                        fontSize: 14.sp,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ),
                                ),
                                SizedBox(width: 12.w),
                                Expanded(
                                  flex: 2,
                                  child: ElevatedButton(
                                    onPressed: canInvest ? submit : null,
                                    style: ElevatedButton.styleFrom(
                                      backgroundColor: AppColors.primary,
                                      disabledBackgroundColor: AppColors.primary
                                          .withValues(alpha: 0.4),
                                      shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(
                                          10.r,
                                        ),
                                      ),
                                      padding: EdgeInsets.symmetric(
                                        vertical: 13.h,
                                      ),
                                      elevation: 0,
                                    ),
                                    child:
                                        submitting
                                            ? SizedBox(
                                              height: 18.h,
                                              child: CommonLoadingWidget(
                                                size: 18,
                                                color:
                                                    AppColors
                                                        .onColoredBackground,
                                              ),
                                            )
                                            : Text(
                                              TranslationUtils.tr(
                                                'pmam_fund_manager_view_confirm_investment',
                                              ),
                                              style: AppTextStyles.bodyText
                                                  .copyWith(
                                                    color:
                                                        AppColors
                                                            .onColoredBackground,
                                                    fontSize: 14.sp,
                                                    fontWeight: FontWeight.w700,
                                                  ),
                                            ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
    ).whenComplete(() => sheetOpen = false);
  }

  /// Small bordered message used inside the Invest drawer.
  Widget _sheetNotice(String text, Color color, {Widget? action}) {
    return Container(
      width: double.infinity,
      padding: EdgeInsets.symmetric(horizontal: 12.w, vertical: 10.h),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(10.r),
        border: Border.all(color: color.withValues(alpha: 0.3)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            text,
            style: AppTextStyles.bodyText.copyWith(
              fontSize: 12.sp,
              color: color,
              fontWeight: FontWeight.w500,
            ),
          ),
          if (action != null)
            Align(alignment: AlignmentDirectional.centerEnd, child: action),
        ],
      ),
    );
  }

  Widget _summaryRow(
    String label,
    String value, {
    Color? valueColor,
    bool isFirst = false,
    bool isLast = false,
  }) {
    return Padding(
      padding: EdgeInsets.symmetric(horizontal: 16.w, vertical: 12.h),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: AppTextStyles.bodyText.copyWith(
              fontSize: 11.sp,
              color: AppColors.textGrey,
            ),
          ),
          SizedBox(height: 4.h),
          Text(
            value,
            style: AppTextStyles.bodyText.copyWith(
              fontSize: 14.sp,
              fontWeight: FontWeight.w700,
              color: valueColor ?? AppColors.textPrimary,
            ),
          ),
        ],
      ),
    );
  }

  Widget _summaryDivider() {
    return Divider(height: 1, color: AppColors.border);
  }

  @override
  Widget build(BuildContext context) {
    final showContent = !_loadingProfile && _profile.isNotEmpty;
    final description = _summary.description;
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        scrolledUnderElevation: 0,
        backgroundColor: AppColors.background,
        elevation: 0,
        centerTitle: true,
        leading: AppSvgBackButton(
          onPressed: () => Get.back(),
          iconWidth: 30.w,
          iconHeight: 30.h,
        ),
        title: Text(
          TranslationUtils.tr('pmam_fund_manager_view_fund_manager'),
          style: _ts(16.sp, FontWeight.w800, AppColors.textPrimary),
        ),
      ),
      bottomNavigationBar: showContent ? _buildInvestBar() : null,
      body:
          _loadingProfile
              ? Center(
                child: CircularProgressIndicator(color: AppColors.primary),
              )
              : _profile.isEmpty
              ? _buildEmpty()
              : RefreshIndicator(
                color: AppColors.primary,
                onRefresh: _loadProfile,
                child: ListView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: EdgeInsets.fromLTRB(12.w, 6.h, 12.w, 16.h),
                  children: [
                    _buildHeroCard(),
                    SizedBox(height: 10.h),
                    _buildStatsGrid(),
                    if (description.isNotEmpty) ...[
                      SizedBox(height: 10.h),
                      _buildAboutCard(description),
                    ],
                    if (_planError.isNotEmpty) ...[
                      SizedBox(height: 10.h),
                      _buildPlanErrorBanner(),
                    ],
                    SizedBox(height: 10.h),
                    _buildPerformanceChart(),
                    SizedBox(height: 10.h),
                    _buildOpenPositionsSection(),
                    SizedBox(height: 10.h),
                    _buildTradeHistory(),
                  ],
                ),
              ),
    );
  }

  ({
    double profit,
    double pnl,
    double aum,
    int investors,
    double commission,
    double minInv,
    String risk,
    double drawdown,
    String description,
  })
  get _summary {
    final s =
        (_profile['performance_summary'] is Map)
            ? Map<String, dynamic>.from(_profile['performance_summary'] as Map)
            : <String, dynamic>{};
    final plan = _selectedPlan;
    final perf = plan?['performance'];
    final risk =
        (plan?['risk_information'] ?? TranslationUtils.tr('pmam_risk_1_title'))
            .toString();
    return (
      profit: _num(s['total_profit']),
      pnl: _num(s['total_pnl_value']),
      aum: _num(_profile['total_aum']),
      investors: _num(_profile['total_investors']).toInt(),
      commission: _num(plan?['commission_percentage']),
      minInv: _num(plan?['minimum_investment']),
      risk: risk.isNotEmpty ? risk : TranslationUtils.tr('pmam_moderate_risk'),
      drawdown: perf is Map ? _num(perf['max_drawdown']) : 0,
      description: (plan?['strategy_description'] ?? '').toString(),
    );
  }

  // ── Hero ────────────────────────────────────────────────────────────────

  Widget _buildHeroCard() {
    final s = _summary;
    final name = (_profile['manager_name'] ?? '—').toString();
    final planName = (_selectedPlan?['plan_name'] ?? '').toString().trim();
    final since = (_profile['member_since'] ?? '').toString();
    final fg = AppColors.onColoredBackground;
    final soft = fg.withValues(alpha: 0.75);

    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(18.r),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            AppColors.primary,
            Color.lerp(AppColors.primary, AppColors.pureBlack, 0.35)!,
          ],
        ),
        boxShadow: [
          BoxShadow(
            color: AppColors.primary.withValues(alpha: 0.2),
            blurRadius: 14,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Stack(
        children: [
          PositionedDirectional(
            top: -50.w,
            end: -30.w,
            child: _GlowCircle(size: 130.w, color: fg),
          ),
          Padding(
            padding: EdgeInsets.all(12.w),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _HeroAvatar(initials: _initials, color: fg),
                    SizedBox(width: 10.w),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            (planName.isNotEmpty ? planName : name)
                                .toUpperCase(),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: _ts(15.sp, FontWeight.w800, fg, height: 1.2),
                          ),
                          if (planName.isNotEmpty) ...[
                            SizedBox(height: 2.h),
                            Text(
                              TranslationUtils.trArgs('pmam_by_manager', {
                                'name': name,
                              }),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: _ts(11.sp, FontWeight.w600, soft),
                            ),
                          ],
                          SizedBox(height: 6.h),
                          Wrap(
                            spacing: 6.w,
                            runSpacing: 4.h,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              _GlassChip(
                                icon: Icons.verified_rounded,
                                text: TranslationUtils.tr(
                                  'pmam_fund_manager_caps',
                                ),
                                color: fg,
                              ),
                              Text(
                                since.isNotEmpty
                                    ? TranslationUtils.trArgs(
                                      'pmam_member_since',
                                      {'date': since},
                                    )
                                    : TranslationUtils.tr(
                                      'pmam_verified_manager',
                                    ),
                                style: _ts(10.sp, FontWeight.w500, soft),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    SizedBox(width: 6.w),
                    _GlassChip(
                      icon: Icons.shield_rounded,
                      text: s.risk,
                      color: fg,
                    ),
                  ],
                ),
                SizedBox(height: 10.h),
                Divider(height: 1, color: fg.withValues(alpha: 0.18)),
                SizedBox(height: 10.h),
                IntrinsicHeight(
                  child: Row(
                    children: [
                      Expanded(
                        child: _HeroFigure(
                          label: TranslationUtils.tr('pmam_gain_caps'),
                          value: '${s.profit.toStringAsFixed(1)}%',
                          positive: s.profit >= 0,
                          color: fg,
                        ),
                      ),
                      VerticalDivider(
                        width: 20.w,
                        thickness: 1,
                        color: fg.withValues(alpha: 0.18),
                      ),
                      Expanded(
                        child: _HeroFigure(
                          label: TranslationUtils.tr('pmam_total_pnl_caps'),
                          value: _money(s.pnl),
                          positive: s.pnl >= 0,
                          color: fg,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ── Key stats ───────────────────────────────────────────────────────────

  Widget _buildStatsGrid() {
    final s = _summary;
    return _SectionCard(
      padding: EdgeInsets.symmetric(vertical: 4.h),
      child: Column(
        children: [
          IntrinsicHeight(
            child: Row(
              children: [
                _StatTile(
                  label: TranslationUtils.tr('pmam_total_aum_caps'),
                  value: _money(s.aum),
                ),
                const _StatDivider(),
                _StatTile(
                  label: TranslationUtils.tr('pmam_investors_caps'),
                  value: '${s.investors}',
                ),
                const _StatDivider(),
                _StatTile(
                  label: TranslationUtils.tr('pmam_commission_caps'),
                  value: '${s.commission.toStringAsFixed(2)}%',
                ),
              ],
            ),
          ),
          Divider(
            height: 1,
            indent: 12.w,
            endIndent: 12.w,
            color: AppColors.divider,
          ),
          IntrinsicHeight(
            child: Row(
              children: [
                _StatTile(
                  label: TranslationUtils.tr(
                    'trader_details_screen_floating_profit',
                  ),
                  value: '\$0',
                  valueColor: AppColors.green,
                ),
                const _StatDivider(),
                _StatTile(
                  label: TranslationUtils.tr('pmam_max_drawdown_caps'),
                  value: '-${s.drawdown.toStringAsFixed(2)}%',
                  valueColor: AppColors.error,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildAboutCard(String description) {
    return _SectionCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _SectionHeader(
            icon: Icons.notes_rounded,
            title: TranslationUtils.tr('general_description'),
          ),
          SizedBox(height: 8.h),
          Text(
            description,
            maxLines: 4,
            overflow: TextOverflow.ellipsis,
            style: _ts(
              12.sp,
              FontWeight.w400,
              AppColors.textPrimary,
              height: 1.45,
            ),
          ),
        ],
      ),
    );
  }

  // ── Sticky invest bar ───────────────────────────────────────────────────

  Widget _buildInvestBar() {
    final hasInvestment = _hasInvestment;
    final fg =
        hasInvestment ? AppColors.pureWhite : AppColors.onColoredBackground;
    final minLabel = TranslationUtils.tr(
      'pmam_manager_detail_screen_min_investment',
    ).replaceAll(RegExp(r'[:：]\s*$'), '');
    final radius = BorderRadius.circular(14.r);

    return DecoratedBox(
      decoration: BoxDecoration(
        color: AppColors.card,
        border: Border(top: BorderSide(color: AppColors.divider)),
        boxShadow: [
          BoxShadow(
            color: AppColors.shadow,
            blurRadius: 16,
            offset: const Offset(0, -4),
          ),
        ],
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: EdgeInsets.fromLTRB(12.w, 8.h, 12.w, 8.h),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      minLabel,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: _ts(9.5.sp, FontWeight.w500, AppColors.textGrey),
                    ),
                    SizedBox(height: 1.h),
                    Text(
                      '\$${_summary.minInv.toStringAsFixed(0)}',
                      style: _ts(16.sp, FontWeight.w800, AppColors.textPrimary),
                    ),
                  ],
                ),
              ),
              SizedBox(width: 12.w),
              Material(
                color: hasInvestment ? AppColors.green : AppColors.primary,
                borderRadius: radius,
                child: InkWell(
                  borderRadius: radius,
                  onTap: () {
                    if (!hasInvestment) {
                      _showInvestSheet(context);
                    } else {
                      Get.toNamed(
                        Routes.PMAM_MY_INVESTMENT,
                        arguments: {'managerCode': _managerCode},
                      );
                    }
                  },
                  child: Padding(
                    padding: EdgeInsets.symmetric(
                      horizontal: 18.w,
                      vertical: 10.h,
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          hasInvestment
                              ? Icons.pie_chart_rounded
                              : Icons.trending_up_rounded,
                          size: 16.sp,
                          color: fg,
                        ),
                        SizedBox(width: 6.w),
                        Text(
                          hasInvestment
                              ? TranslationUtils.tr('pmam_my_investment')
                              : TranslationUtils.tr(
                                'pmam_manager_detail_screen_invest_now',
                              ),
                          style: _ts(13.sp, FontWeight.w800, fg),
                        ),
                      ],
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

  static const List<String> _chartRanges = [
    '1W',
    '1M',
    '3M',
    '6M',
    '1Y',
    'All',
  ];

  /// Cumulative closed-trade P&L inside the selected range. Built from
  /// `managers/{code}/trades` because `managers/{code}` has no time series.
  /// x = close time in epoch ms, y = running P&L (starts at 0 at range start).
  List<FlSpot> _buildPnlSpots() {
    final closedTrades = <(DateTime, double)>[];
    for (final trade in _trades) {
      final closedAt = DateTime.tryParse(
        (trade['close_time'] ?? '').toString(),
      );
      if (closedAt == null) continue;
      closedTrades.add((closedAt, _num(trade['profit'])));
    }
    if (closedTrades.isEmpty) return [];
    closedTrades.sort((a, b) => a.$1.compareTo(b.$1));

    final rangeDays = switch (_chartRange) {
      '1W' => 7,
      '1M' => 30,
      '3M' => 90,
      '6M' => 180,
      '1Y' => 365,
      _ => null,
    };
    final rangeStart =
        rangeDays == null
            ? closedTrades.first.$1
            // Anchor to the latest trade so an idle manager still has a chart.
            : closedTrades.last.$1.subtract(Duration(days: rangeDays));
    final inRange = closedTrades.where((t) => !t.$1.isBefore(rangeStart));
    if (inRange.isEmpty) return [];

    var cumulativePnl = 0.0;
    final spots = [FlSpot(rangeStart.millisecondsSinceEpoch.toDouble(), 0)];
    for (final (closedAt, profit) in inRange) {
      cumulativePnl += profit;
      spots.add(
        FlSpot(closedAt.millisecondsSinceEpoch.toDouble(), cumulativePnl),
      );
    }
    return spots;
  }

  String _chartDateLabel(double epochMs) {
    final date = DateTime.fromMillisecondsSinceEpoch(epochMs.toInt());
    final month = date.month.toString().padLeft(2, '0');
    final day = date.day.toString().padLeft(2, '0');
    return '$month-$day';
  }

  Widget _buildPerformanceChart() {
    return _SectionCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _SectionHeader(
            icon: Icons.insights_rounded,
            title: TranslationUtils.tr('portfolio_performance'),
          ),
          SizedBox(height: 10.h),
          Container(
            padding: EdgeInsets.all(2.w),
            decoration: BoxDecoration(
              color: AppColors.surface,
              borderRadius: BorderRadius.circular(10.r),
            ),
            child: Row(
              children: [
                for (final range in _chartRanges)
                  Expanded(
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () => setState(() => _chartRange = range),
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 220),
                        curve: Curves.easeOutCubic,
                        padding: EdgeInsets.symmetric(vertical: 5.h),
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color:
                              range == _chartRange
                                  ? AppColors.primary
                                  : Colors.transparent,
                          borderRadius: BorderRadius.circular(8.r),
                        ),
                        child: Text(
                          range,
                          style: _ts(
                            10.sp,
                            FontWeight.w700,
                            range == _chartRange
                                ? AppColors.onColoredBackground
                                : AppColors.textGrey,
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          SizedBox(height: 12.h),
          SizedBox(height: 160.h, child: _buildPerformanceChartBody()),
        ],
      ),
    );
  }

  Widget _buildPerformanceChartBody() {
    if (_loadingTrades) {
      return Center(child: CircularProgressIndicator(color: AppColors.primary));
    }
    final spots = _buildPnlSpots();
    if (spots.length < 2) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.ssid_chart_rounded,
              size: 32.sp,
              color: AppColors.textGreyLight,
            ),
            SizedBox(height: 8.h),
            Text(
              TranslationUtils.tr(
                'master_dashboard_overview_tab_no_performance_data_for_this_range',
              ),
              textAlign: TextAlign.center,
              style: _ts(11.sp, FontWeight.w500, AppColors.textGrey),
            ),
          ],
        ),
      );
    }

    final minX = spots.first.x;
    var maxX = spots.last.x;
    // A single trade closing at the range start would give a zero-width axis.
    if (maxX - minX < Duration.millisecondsPerDay) {
      maxX = minX + Duration.millisecondsPerDay;
    }

    var minY = 0.0;
    var maxY = 0.0;
    for (final spot in spots) {
      if (spot.y < minY) minY = spot.y;
      if (spot.y > maxY) maxY = spot.y;
    }
    final ySpan = (maxY - minY) == 0 ? 1.0 : maxY - minY;
    minY -= ySpan * 0.1;
    maxY += ySpan * 0.1;
    final yInterval = (maxY - minY) / 4;
    final xInterval = (maxX - minX) / 3;

    return LineChart(
      LineChartData(
        minX: minX,
        maxX: maxX,
        minY: minY,
        maxY: maxY,
        gridData: FlGridData(
          show: true,
          drawVerticalLine: false,
          horizontalInterval: yInterval,
          getDrawingHorizontalLine: (value) {
            return FlLine(
              color: AppColors.divider,
              strokeWidth: 1,
              dashArray: const [4, 4],
            );
          },
        ),
        titlesData: FlTitlesData(
          show: true,
          rightTitles: const AxisTitles(
            sideTitles: SideTitles(showTitles: false),
          ),
          topTitles: const AxisTitles(
            sideTitles: SideTitles(showTitles: false),
          ),
          bottomTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              reservedSize: 22,
              interval: xInterval,
              getTitlesWidget:
                  (value, meta) => _bottomTitle(
                    value == minX
                        ? TranslationUtils.tr('transaction_history_start')
                        : _chartDateLabel(value),
                  ),
            ),
          ),
          leftTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              interval: yInterval,
              reservedSize: 48,
              getTitlesWidget: (value, meta) {
                // Edge labels collide with the padded min/max gridlines.
                if (value == meta.min || value == meta.max) {
                  return const SizedBox.shrink();
                }
                return Text(
                  _money(value),
                  maxLines: 1,
                  style: _ts(9.sp, FontWeight.w500, AppColors.textGreyLight),
                );
              },
            ),
          ),
        ),
        borderData: FlBorderData(show: false),
        lineBarsData: [
          LineChartBarData(
            spots: spots,
            color: AppColors.primary,
            barWidth: 2.5,
            isCurved: true,
            preventCurveOverShooting: true,
            isStrokeCapRound: true,
            dotData: const FlDotData(show: false),
            belowBarData: BarAreaData(
              show: true,
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  AppColors.primary.withValues(alpha: 0.25),
                  AppColors.primary.withValues(alpha: 0.0),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _bottomTitle(String text) {
    return Padding(
      padding: EdgeInsets.only(top: 8.0),
      child: Text(
        text,
        style: _ts(9.sp, FontWeight.w500, AppColors.textGreyLight),
      ),
    );
  }

  Widget _buildOpenPositionsSection() {
    final visible =
        _showAllOpenPositions
            ? _openPositions.length
            : (_openPositions.length > 5 ? 5 : _openPositions.length);
    return _SectionCard(
      padding: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: EdgeInsets.fromLTRB(12.w, 12.h, 12.w, 4.h),
            child: _SectionHeader(
              icon: Icons.radar_rounded,
              title: TranslationUtils.tr('dashboard_open_positions'),
              trailing: _CountPill(
                text: TranslationUtils.trArgs('pmam_count_live', {
                  'count': '${_openPositions.length}',
                }),
                color: AppColors.green,
                live: true,
              ),
            ),
          ),
          if (_loadingOpen)
            const _ListLoading()
          else if (_openPositions.isEmpty)
            _ListNote(
              icon: Icons.hourglass_empty_rounded,
              text: TranslationUtils.tr(
                'pmam_fund_manager_view_no_open_positions',
              ),
            )
          else ...[
            for (var i = 0; i < visible; i++) ...[
              if (i > 0) const _TileDivider(),
              _openPositionTile(_openPositions[i]),
            ],
            if (_openPositions.length > 5 && !_showAllOpenPositions)
              _ViewAllButton(
                onTap: () => setState(() => _showAllOpenPositions = true),
              ),
          ],
          SizedBox(height: 8.h),
        ],
      ),
    );
  }

  Widget _openPositionTile(Map<String, dynamic> p) {
    final type = (p['type'] ?? 0).toString();
    final isBuy = type == '0' || type.toLowerCase() == 'buy';
    final lot = _num(p['lot_size']);
    final openTime = (p['open_time'] ?? '—').toString();
    return _TradeTile(
      symbol: (p['symbol'] ?? '—').toString(),
      isBuy: isBuy,
      subtitle:
          '${TranslationUtils.trArgs('pmam_lot_suffix', {'lots': lot.toStringAsFixed(2)})}'
          '  ·  ${openTime.length > 10 ? openTime.substring(0, 10) : openTime}',
      value: (p['open_price'] ?? '—').toString(),
      valueColor: AppColors.textPrimary,
      caption: TranslationUtils.tr('trading_order_open_price'),
    );
  }

  Widget _buildTradeHistory() {
    final visible =
        _showAllTrades
            ? _trades.length
            : (_trades.length > 5 ? 5 : _trades.length);
    return _SectionCard(
      padding: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: EdgeInsets.fromLTRB(12.w, 12.h, 12.w, 4.h),
            child: _SectionHeader(
              icon: Icons.history_rounded,
              title: TranslationUtils.tr('my_clients_screen_trade_history'),
              trailing: _CountPill(
                text: TranslationUtils.trArgs('pmam_count_trades', {
                  'count': '${_trades.length}',
                }),
                color: AppColors.primary,
              ),
            ),
          ),
          if (_loadingTrades)
            const _ListLoading()
          else if (_trades.isEmpty)
            _ListNote(
              icon: Icons.receipt_long_rounded,
              text: TranslationUtils.tr(
                'pmam_fund_manager_view_no_trades_available',
              ),
            )
          else ...[
            for (var i = 0; i < visible; i++) ...[
              if (i > 0) const _TileDivider(),
              _buildTradeRow(_trades[i]),
            ],
            if (_trades.length > 5 && !_showAllTrades)
              _ViewAllButton(
                onTap: () => setState(() => _showAllTrades = true),
              ),
          ],
          SizedBox(height: 8.h),
        ],
      ),
    );
  }

  Widget _buildTradeRow(Map<String, dynamic> t) {
    final typeStr = (t['type'] ?? '').toString();
    final profit = _num(t['profit']);
    final closeTime = (t['close_time'] ?? '').toString();

    // Attempting to calculate duration if open_time and close_time exist
    String duration = '0m';
    final openTimeStr = (t['open_time'] ?? '').toString();
    if (openTimeStr.isNotEmpty && closeTime.isNotEmpty) {
      try {
        final o = DateTime.parse(openTimeStr);
        final c = DateTime.parse(closeTime);
        final diff = c.difference(o);
        if (diff.inDays > 0) {
          duration = '${diff.inDays}d ${diff.inHours % 24}h';
        } else if (diff.inHours > 0) {
          duration = '${diff.inHours}h ${diff.inMinutes % 60}m';
        } else {
          duration = '${diff.inMinutes}m';
        }
      } catch (_) {}
    }

    final isBuy = typeStr.toLowerCase() == 'buy' || typeStr == '0';
    final isProfit = profit >= 0;

    return _TradeTile(
      symbol: (t['symbol'] ?? '—').toString(),
      isBuy: isBuy,
      subtitle: closeTime.isNotEmpty ? closeTime : '-',
      value:
          isProfit
              ? '+\$${profit.toStringAsFixed(2)}'
              : '-\$${profit.abs().toStringAsFixed(2)}',
      valueColor: isProfit ? AppColors.green : AppColors.error,
      caption: duration,
      captionIcon: Icons.timer_outlined,
    );
  }

  Widget _buildPlanErrorBanner() {
    return Container(
      padding: EdgeInsetsDirectional.fromSTEB(12.w, 10.h, 6.w, 10.h),
      decoration: BoxDecoration(
        color: AppColors.error.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(16.r),
        border: Border.all(color: AppColors.error.withValues(alpha: 0.25)),
      ),
      child: Row(
        children: [
          Container(
            width: 32.w,
            height: 32.w,
            decoration: BoxDecoration(
              color: AppColors.error.withValues(alpha: 0.12),
              shape: BoxShape.circle,
            ),
            child: Icon(
              Icons.error_outline_rounded,
              size: 17.sp,
              color: AppColors.error,
            ),
          ),
          SizedBox(width: 10.w),
          Expanded(
            child: Text(
              _planError,
              style: _ts(11.5.sp, FontWeight.w500, AppColors.error),
            ),
          ),
          TextButton(
            onPressed:
                _selectedPlan == null
                    ? null
                    : () => _loadPlanData(_selectedPlan!),
            child: Text(
              TranslationUtils.tr('common_retry'),
              style: _ts(12.sp, FontWeight.w800, AppColors.primary),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildEmpty() {
    return Center(
      child: Padding(
        padding: EdgeInsets.symmetric(horizontal: 32.w),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 88.w,
              height: 88.w,
              decoration: BoxDecoration(
                color: AppColors.primary.withValues(alpha: 0.08),
                shape: BoxShape.circle,
              ),
              child: Icon(
                Icons.person_off_rounded,
                size: 40.sp,
                color: AppColors.primary,
              ),
            ),
            SizedBox(height: 16.h),
            Text(
              TranslationUtils.tr('pmam_fund_manager_view_manager_not_found'),
              textAlign: TextAlign.center,
              style: _ts(16.sp, FontWeight.w800, AppColors.textPrimary),
            ),
            SizedBox(height: 6.h),
            Text(
              _managerCode.isEmpty
                  ? TranslationUtils.tr('pmam_no_manager_id_provided')
                  : _profileError.isNotEmpty
                  ? _profileError
                  : TranslationUtils.trArgs('pmam_unable_to_load_profile', {
                    'code': _managerCode,
                  }),
              textAlign: TextAlign.center,
              style: _ts(
                12.5.sp,
                FontWeight.w400,
                AppColors.textGrey,
                height: 1.4,
              ),
            ),
            if (_managerCode.isNotEmpty) ...[
              SizedBox(height: 20.h),
              FilledButton.icon(
                onPressed: _loadProfile,
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.primary,
                  foregroundColor: AppColors.onColoredBackground,
                  padding: EdgeInsets.symmetric(
                    horizontal: 22.w,
                    vertical: 12.h,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14.r),
                  ),
                ),
                icon: Icon(Icons.refresh_rounded, size: 18.sp),
                label: Text(
                  TranslationUtils.tr('common_retry'),
                  style: _ts(
                    13.sp,
                    FontWeight.w800,
                    AppColors.onColoredBackground,
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

TextStyle _ts(
  double size,
  FontWeight weight,
  Color color, {
  double? height,
  double? letterSpacing,
}) => AppTextStyles.bodyText.copyWith(
  fontSize: size,
  fontWeight: weight,
  color: color,
  height: height,
  letterSpacing: letterSpacing,
);

class _GlowCircle extends StatelessWidget {
  const _GlowCircle({required this.size, required this.color});

  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: color.withValues(alpha: 0.08),
        ),
      ),
    );
  }
}

class _HeroAvatar extends StatelessWidget {
  const _HeroAvatar({required this.initials, required this.color});

  final String initials;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final size = 44.w;
    return SizedBox(
      width: size + 2.w,
      height: size + 2.w,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Container(
            width: size,
            height: size,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: color.withValues(alpha: 0.16),
              border: Border.all(
                color: color.withValues(alpha: 0.45),
                width: 1.5,
              ),
            ),
            child: Text(initials, style: _ts(15.sp, FontWeight.w800, color)),
          ),
          PositionedDirectional(
            end: 0,
            bottom: 0,
            child: Container(
              padding: EdgeInsets.all(2.w),
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: AppColors.card,
              ),
              child: Icon(
                Icons.verified_rounded,
                size: 12.sp,
                color: AppColors.green,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _GlassChip extends StatelessWidget {
  const _GlassChip({
    required this.icon,
    required this.text,
    required this.color,
  });

  final IconData icon;
  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.symmetric(horizontal: 7.w, vertical: 3.h),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(20.r),
        border: Border.all(color: color.withValues(alpha: 0.25)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 10.sp, color: color),
          SizedBox(width: 3.w),
          Text(
            text,
            style: _ts(8.5.sp, FontWeight.w700, color, letterSpacing: 0.3),
          ),
        ],
      ),
    );
  }
}

class _HeroFigure extends StatelessWidget {
  const _HeroFigure({
    required this.label,
    required this.value,
    required this.positive,
    required this.color,
  });

  final String label;
  final String value;
  final bool positive;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final tone = positive ? AppColors.green : AppColors.error;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: _ts(
            9.sp,
            FontWeight.w700,
            color.withValues(alpha: 0.75),
            letterSpacing: 0.6,
          ),
        ),
        SizedBox(height: 4.h),
        Row(
          children: [
            Container(
              width: 18.w,
              height: 18.w,
              decoration: BoxDecoration(color: tone, shape: BoxShape.circle),
              child: Icon(
                positive
                    ? Icons.arrow_upward_rounded
                    : Icons.arrow_downward_rounded,
                size: 12.sp,
                color: AppColors.pureWhite,
              ),
            ),
            SizedBox(width: 6.w),
            Expanded(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: AlignmentDirectional.centerStart,
                child: Text(value, style: _ts(18.sp, FontWeight.w800, color)),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _StatTile extends StatelessWidget {
  const _StatTile({required this.label, required this.value, this.valueColor});

  final String label;
  final String value;
  final Color? valueColor;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Padding(
        padding: EdgeInsets.symmetric(horizontal: 6.w, vertical: 9.h),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: _ts(
                8.5.sp,
                FontWeight.w700,
                AppColors.textGrey,
                letterSpacing: 0.4,
              ),
            ),
            SizedBox(height: 3.h),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                value,
                style: _ts(
                  13.sp,
                  FontWeight.w800,
                  valueColor ?? AppColors.textPrimary,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _StatDivider extends StatelessWidget {
  const _StatDivider();

  @override
  Widget build(BuildContext context) {
    return VerticalDivider(
      width: 1,
      thickness: 1,
      indent: 8.h,
      endIndent: 8.h,
      color: AppColors.divider,
    );
  }
}

class _SectionCard extends StatelessWidget {
  const _SectionCard({required this.child, this.padding});

  final Widget child;
  final EdgeInsetsGeometry? padding;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: padding ?? EdgeInsets.all(12.w),
      decoration: BoxDecoration(
        color: AppColors.card,
        borderRadius: BorderRadius.circular(16.r),
        border: Border.all(color: AppColors.divider),
      ),
      child: child,
    );
  }
}

class _SectionHeader extends StatelessWidget {
  const _SectionHeader({
    required this.icon,
    required this.title,
    this.trailing,
  });

  final IconData icon;
  final String title;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Container(
          width: 24.w,
          height: 24.w,
          decoration: BoxDecoration(
            color: AppColors.primary.withValues(alpha: 0.1),
            borderRadius: BorderRadius.circular(7.r),
          ),
          child: Icon(icon, size: 13.sp, color: AppColors.primary),
        ),
        SizedBox(width: 8.w),
        Expanded(
          child: Text(
            title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: _ts(13.sp, FontWeight.w800, AppColors.textPrimary),
          ),
        ),
        if (trailing != null) ...[SizedBox(width: 8.w), trailing!],
      ],
    );
  }
}

class _CountPill extends StatelessWidget {
  const _CountPill({
    required this.text,
    required this.color,
    this.live = false,
  });

  final String text;
  final Color color;
  final bool live;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.symmetric(horizontal: 9.w, vertical: 4.h),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(20.r),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (live) ...[
            Container(
              width: 6.w,
              height: 6.w,
              decoration: BoxDecoration(color: color, shape: BoxShape.circle),
            ),
            SizedBox(width: 5.w),
          ],
          Text(text, style: _ts(10.sp, FontWeight.w700, color)),
        ],
      ),
    );
  }
}

class _TradeTile extends StatelessWidget {
  const _TradeTile({
    required this.symbol,
    required this.isBuy,
    required this.subtitle,
    required this.value,
    required this.valueColor,
    required this.caption,
    this.captionIcon,
  });

  final String symbol;
  final bool isBuy;
  final String subtitle;
  final String value;
  final Color valueColor;
  final String caption;
  final IconData? captionIcon;

  @override
  Widget build(BuildContext context) {
    final side = isBuy ? AppColors.green : AppColors.error;
    return Padding(
      padding: EdgeInsets.symmetric(horizontal: 12.w, vertical: 7.h),
      child: Row(
        children: [
          Container(
            width: 30.w,
            height: 30.w,
            decoration: BoxDecoration(
              color: side.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(9.r),
            ),
            child: Icon(
              isBuy ? Icons.north_east_rounded : Icons.south_east_rounded,
              size: 15.sp,
              color: side,
            ),
          ),
          SizedBox(width: 10.w),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        symbol,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: _ts(
                          12.5.sp,
                          FontWeight.w800,
                          AppColors.textPrimary,
                        ),
                      ),
                    ),
                    SizedBox(width: 6.w),
                    Container(
                      padding: EdgeInsets.symmetric(
                        horizontal: 6.w,
                        vertical: 1.5.h,
                      ),
                      decoration: BoxDecoration(
                        color: side.withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(6.r),
                      ),
                      child: Text(
                        isBuy ? 'BUY' : 'SELL',
                        style: _ts(
                          8.5.sp,
                          FontWeight.w800,
                          side,
                          letterSpacing: 0.4,
                        ),
                      ),
                    ),
                  ],
                ),
                SizedBox(height: 2.h),
                Text(
                  subtitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: _ts(9.5.sp, FontWeight.w500, AppColors.textGrey),
                ),
              ],
            ),
          ),
          SizedBox(width: 8.w),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(value, style: _ts(12.5.sp, FontWeight.w800, valueColor)),
              SizedBox(height: 2.h),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (captionIcon != null) ...[
                    Icon(
                      captionIcon,
                      size: 11.sp,
                      color: AppColors.textGreyLight,
                    ),
                    SizedBox(width: 3.w),
                  ],
                  Text(
                    caption,
                    style: _ts(10.sp, FontWeight.w500, AppColors.textGreyLight),
                  ),
                ],
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _TileDivider extends StatelessWidget {
  const _TileDivider();

  @override
  Widget build(BuildContext context) {
    return Divider(
      height: 1,
      thickness: 1,
      indent: 52.w,
      endIndent: 12.w,
      color: AppColors.divider,
    );
  }
}

class _ViewAllButton extends StatelessWidget {
  const _ViewAllButton({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(12.w, 4.h, 12.w, 2.h),
      child: Material(
        color: AppColors.primary.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(10.r),
        child: InkWell(
          borderRadius: BorderRadius.circular(10.r),
          onTap: onTap,
          child: Padding(
            padding: EdgeInsets.symmetric(vertical: 8.h),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  TranslationUtils.tr('pmam_fund_manager_view_view_all'),
                  style: _ts(12.sp, FontWeight.w800, AppColors.primary),
                ),
                SizedBox(width: 4.w),
                Icon(
                  Icons.keyboard_arrow_down_rounded,
                  size: 18.sp,
                  color: AppColors.primary,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _ListLoading extends StatelessWidget {
  const _ListLoading();

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.symmetric(vertical: 24.h),
      child: Center(
        child: SizedBox(
          width: 24.w,
          height: 24.w,
          child: CircularProgressIndicator(
            strokeWidth: 2.5,
            color: AppColors.primary,
          ),
        ),
      ),
    );
  }
}

class _ListNote extends StatelessWidget {
  const _ListNote({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.symmetric(horizontal: 12.w, vertical: 14.h),
      child: Column(
        children: [
          Container(
            width: 38.w,
            height: 38.w,
            decoration: BoxDecoration(
              color: AppColors.surface,
              shape: BoxShape.circle,
            ),
            child: Icon(icon, size: 18.sp, color: AppColors.textGreyLight),
          ),
          SizedBox(height: 8.h),
          Text(
            text,
            textAlign: TextAlign.center,
            style: _ts(12.sp, FontWeight.w500, AppColors.textGrey),
          ),
        ],
      ),
    );
  }
}
