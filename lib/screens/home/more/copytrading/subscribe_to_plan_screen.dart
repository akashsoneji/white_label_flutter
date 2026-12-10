import 'package:crm_app/constants/api_const.dart';
import 'package:crm_app/constants/color.dart';
import 'package:crm_app/constants/text_styles.dart';
import 'package:crm_app/controllers/copy_trading/copy_trading_copier_subscriptions_controller.dart';
import 'package:crm_app/controllers/copy_trading/copy_trading_hub_controller.dart';
import 'package:crm_app/controllers/copy_trading/copy_trading_master_details_controller.dart';
import 'package:crm_app/controllers/copy_trading/copy_trading_subscribe_controller.dart';
import 'package:crm_app/services/api_service.dart';
import 'package:crm_app/services/language_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:get/get.dart';
import 'package:crm_app/widgets/app_svg_back_button.dart';
import 'package:crm_app/widgets/labeled_app_text_field.dart';
import 'package:crm_app/utils/copy_trading_format.dart';
import 'package:crm_app/widgets/custom_toast.dart';
import 'package:crm_app/widgets/app_select_field.dart';
import 'package:crm_app/routes/app_pages.dart';
import 'package:crm_app/screens/wallet/view_models/wallet_controller.dart';

class SubscribeToPlanScreen extends StatefulWidget {
  final String masterCode;
  final CopyTradingPlan plan;

  /// When set, opens on copy settings (step 2) and saves via PUT `.../subscriptions/{id}/update`.
  final CopierSubscriptionItem? editSubscription;
  const SubscribeToPlanScreen({
    super.key,
    required this.masterCode,
    required this.plan,
    this.editSubscription,
  });

  @override
  State<SubscribeToPlanScreen> createState() => _SubscribeToPlanScreenState();
}

class _SubscribeToPlanScreenState extends State<SubscribeToPlanScreen> {
  late final CopyTradingMasterDetailsController masterController;
  CopyTradingSubscribeController? controller;
  final _selectedPlan = Rxn<CopyTradingPlan>();
  final _step = 0.obs; // 0: plan+account, 1: settings+subscribe
  final _customMultiplier = false.obs;
  final _multiplierCtrl = TextEditingController();
  final _investmentCtrl = TextEditingController();
  final _fixedLotCtrl = TextEditingController();
  final _multiplierOnlyCtrl = TextEditingController();
  final _mirrorRatioCtrl = TextEditingController();
  final _riskPercentCtrl = TextEditingController();
  final _riskSlPipsCtrl = TextEditingController();
  final _dynamicDdCtrl = TextEditingController();
  final _dynamicReduceCtrl = TextEditingController();
  final _fixedRatioProfitStepCtrl = TextEditingController();
  final _fixedRatioLotStepCtrl = TextEditingController();
  final _tpCtrl = TextEditingController();
  final _slCtrl = TextEditingController();
  final _maxDrawdownCtrl = TextEditingController();
  final _dailyLossCtrl = TextEditingController();
  final _equityFloorCtrl = TextEditingController();

  final _editLoading = true.obs;
  final _editLoadError = ''.obs;

  bool get _isEditMode => widget.editSubscription != null;

  void _showTopError(String message) {
    final msg = message.trim();
    if (msg.isEmpty) return;
    // Use app's existing notification/toast UI (matches other screens)
    CustomToastService.showError(
      title: TranslationUtils.tr('general_error'),
      message: msg,
      duration: const Duration(milliseconds: 2500),
      position: SnackPosition.TOP,
    );
  }

  void _showTopSuccess({required String title, required String message}) {
    final msg = message.trim();
    if (msg.isEmpty) return;
    CustomToastService.showSuccess(
      title: title,
      message: msg,
      duration: const Duration(milliseconds: 2500),
      position: SnackPosition.TOP,
    );
  }

  @override
  void initState() {
    super.initState();

    masterController = Get.put(
      CopyTradingMasterDetailsController(masterCode: widget.masterCode),
      tag: 'master:${widget.masterCode}',
    );

    // initial plan (will be replaced by API plans if available)
    _selectedPlan.value = widget.plan;
    _ensureSubscribeController(widget.plan.planId);
    if (_isEditMode) {
      _step.value = 1;
      _editLoading.value = true;
      WidgetsBinding.instance.addPostFrameCallback(
        (_) => _loadEditSubscription(),
      );
    } else {
      _editLoading.value = false;
    }
  }

  Future<void> _loadEditSubscription() async {
    final item = widget.editSubscription;
    if (item == null) return;
    _editLoadError.value = '';
    _editLoading.value = true;
    try {
      final res = await ApiService.get(
        endpoint: ApiConstants.copyTradingCopierSubscriptionDetail(item.id),
        queryParameters: {
          '_t': DateTime.now().millisecondsSinceEpoch.toString(),
        },
      );
      if (!res.success || res.data == null) {
        _editLoadError.value =
            res.message ??
            TranslationUtils.tr('copy_trading_failed_to_load_subscription');
        return;
      }
      final root = res.data;
      Map<String, dynamic>? subJson;
      if (root is Map) {
        final inner = root['data'];
        if (inner is Map) {
          final s = inner['subscription'];
          if (s is Map) subJson = s.cast<String, dynamic>();
        }
      }
      if (subJson == null) {
        _editLoadError.value = TranslationUtils.tr(
          'copy_trading_invalid_subscription_detail',
        );
        return;
      }

      final sub = controller;
      if (sub == null) return;
      sub.applySubscriptionDetail(subJson);
      _syncControllersFromSubscribe(sub);
      await sub.loadSafetySettings();

      await sub.loadEligibleAccounts(showLoading: true);
      final matched = _matchEligibleAccount(
        sub.eligibleAccounts,
        item,
        subJson,
      );
      if (matched != null) {
        sub.selectedAccount.value = matched;
      }
    } catch (e) {
      _editLoadError.value = 'Load error: $e';
    } finally {
      _editLoading.value = false;
    }
  }

  void _syncControllersFromSubscribe(CopyTradingSubscribeController sub) {
    _fixedLotCtrl.text = sub.fixedLotSize.value.toString();
    _multiplierOnlyCtrl.text = sub.multiplierOnly.value.toString();
    _mirrorRatioCtrl.text = sub.mirrorRatio.value.toString();
    _riskPercentCtrl.text = sub.percentageRisk.value.toString();
    _riskSlPipsCtrl.text = sub.percentageRiskSlPips.value.toString();
    _dynamicDdCtrl.text = sub.dynamicDrawdownThreshold.value.toString();
    _dynamicReduceCtrl.text = sub.dynamicReductionRatio.value.toString();
    _fixedRatioProfitStepCtrl.text = sub.fixedRatioProfitStep.value.toString();
    _fixedRatioLotStepCtrl.text = sub.fixedRatioLotStep.value.toString();
    final inv = widget.editSubscription?.capitalAmount;
    if (inv != null) _investmentCtrl.text = inv.toString();
    if (sub.overridesSlTp.value) {
      if (sub.slTpMode.value == 'pip') {
        _tpCtrl.text = sub.takeProfitPips.value.toString();
        _slCtrl.text = sub.stopLossPips.value.toString();
      } else {
        _tpCtrl.text = sub.takeProfitDollar.value.toString();
        _slCtrl.text = sub.stopLossDollar.value.toString();
      }
    } else {
      _tpCtrl.text = '';
      _slCtrl.text = '';
    }
    _customMultiplier.value = false;
    _multiplierCtrl.text = '';
    _maxDrawdownCtrl.text = _numText(sub.maxDrawdownPct.value);
    _dailyLossCtrl.text = _numText(sub.dailyLossPct.value);
    _equityFloorCtrl.text = _numText(sub.equityFloor.value);
  }

  String _numText(double? v) => v == null ? '' : _fmtNum(v);

  /// Empty → null (broker default). Returns false when the text is not a number.
  bool _readLimit(TextEditingController ctrl, RxnDouble target) {
    final t = ctrl.text.trim();
    if (t.isEmpty) {
      target.value = null;
      return true;
    }
    final v = double.tryParse(t);
    if (v == null) return false;
    target.value = v;
    return true;
  }

  String _lossLimitFieldName(LossLimitField f) => switch (f) {
    LossLimitField.maxDrawdown => TranslationUtils.tr(
      'copy_trading_max_drawdown_short',
    ),
    LossLimitField.dailyLoss => TranslationUtils.tr(
      'copy_trading_daily_loss_short',
    ),
    LossLimitField.equityFloor => TranslationUtils.tr(
      'copy_trading_equity_floor_short',
    ),
  };

  /// Same texts as the web Start Copy drawer.
  String _lossLimitMessage(LossLimitIssue issue) {
    final field = _lossLimitFieldName(issue.field);
    switch (issue.problem) {
      case LossLimitProblem.outOfRange:
        return issue.field == LossLimitField.equityFloor
            ? TranslationUtils.tr('copy_trading_equity_floor_invalid')
            : TranslationUtils.trArgs('copy_trading_loss_limit_pct_range', {
              'field': field,
            });
      case LossLimitProblem.aboveMax:
        return TranslationUtils.trArgs('copy_trading_loss_limit_above_cap', {
          'field': field,
          'cap': _fmtNum(issue.limit),
        });
      case LossLimitProblem.belowMin:
        return TranslationUtils.trArgs('copy_trading_equity_floor_at_least', {
          'min': '\$${issue.limit.toStringAsFixed(2)}',
        });
    }
  }

  /// Reads + checks the loss limit fields; shows the error and returns false
  /// when one is wrong. [investment] null skips the equity floor minimum.
  bool _validateLossLimits(
    CopyTradingSubscribeController sub, {
    num? investment,
  }) {
    if (!sub.safety.value.lossLimitsAllowed) return true;
    final fields = {
      LossLimitField.maxDrawdown: (_maxDrawdownCtrl, sub.maxDrawdownPct),
      LossLimitField.dailyLoss: (_dailyLossCtrl, sub.dailyLossPct),
      LossLimitField.equityFloor: (_equityFloorCtrl, sub.equityFloor),
    };
    for (final entry in fields.entries) {
      if (!_readLimit(entry.value.$1, entry.value.$2)) {
        sub.errorMessage.value = _lossLimitMessage(
          LossLimitIssue(entry.key, LossLimitProblem.outOfRange),
        );
        _showTopError(sub.errorMessage.value);
        return false;
      }
    }
    final issue = sub.safety.value.validate(
      maxDrawdownPct: sub.maxDrawdownPct.value,
      dailyLossPct: sub.dailyLossPct.value,
      equityFloor: sub.equityFloor.value,
      investment: investment,
    );
    if (issue == null) return true;
    sub.errorMessage.value = _lossLimitMessage(issue);
    _showTopError(sub.errorMessage.value);
    return false;
  }

  /// Last-step checks the button state already reflects; repeated here so a
  /// tap that races a reload still gets a clear message.
  bool _checkTermsAndKyc(CopyTradingSubscribeController sub) {
    final s = sub.safety.value;
    String? msg;
    if (s.kycRequired) {
      msg = TranslationUtils.tr('copy_trading_kyc_required');
    } else if (s.termsRequired && !sub.termsAccepted.value) {
      msg = TranslationUtils.tr('copy_trading_terms_required_error');
    }
    if (msg == null) return true;
    sub.errorMessage.value = msg;
    _showTopError(msg);
    return false;
  }

  EligibleCopyAccount? _matchEligibleAccount(
    List<EligibleCopyAccount> accounts,
    CopierSubscriptionItem item,
    Map<String, dynamic> subJson,
  ) {
    final midRaw = subJson['mt5_account_id'];
    if (midRaw is num) {
      final id = midRaw.toInt();
      for (final a in accounts) {
        if (a.id == id) return a;
      }
    }
    final digits = item.accountNumber.replaceAll(RegExp(r'[^0-9]'), '');
    if (digits.length >= 4) {
      final suf = digits.substring(digits.length - 4);
      for (final a in accounts) {
        final ad = a.metaAccountNumber.replaceAll(RegExp(r'[^0-9]'), '');
        if (ad.endsWith(suf)) return a;
      }
    }
    return accounts.isNotEmpty ? accounts.first : null;
  }

  @override
  void dispose() {
    _multiplierCtrl.dispose();
    _investmentCtrl.dispose();
    _fixedLotCtrl.dispose();
    _multiplierOnlyCtrl.dispose();
    _mirrorRatioCtrl.dispose();
    _riskPercentCtrl.dispose();
    _riskSlPipsCtrl.dispose();
    _dynamicDdCtrl.dispose();
    _dynamicReduceCtrl.dispose();
    _fixedRatioProfitStepCtrl.dispose();
    _fixedRatioLotStepCtrl.dispose();
    _tpCtrl.dispose();
    _slCtrl.dispose();
    _maxDrawdownCtrl.dispose();
    _dailyLossCtrl.dispose();
    _equityFloorCtrl.dispose();
    final current = controller;
    if (current != null) {
      Get.delete<CopyTradingSubscribeController>(
        tag: '${widget.masterCode}:${current.planId}',
        force: true,
      );
    }
    Get.delete<CopyTradingMasterDetailsController>(
      tag: 'master:${widget.masterCode}',
      force: true,
    );
    super.dispose();
  }

  void _ensureSubscribeController(int planId) {
    final existing = controller;
    if (existing != null && existing.planId == planId) return;

    if (existing != null) {
      Get.delete<CopyTradingSubscribeController>(
        tag: '${widget.masterCode}:${existing.planId}',
        force: true,
      );
    }
    controller = Get.put(
      CopyTradingSubscribeController(
        masterCode: widget.masterCode,
        planId: planId,
        autoSelectFirstAccount: false,
      ),
      tag: '${widget.masterCode}:$planId',
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.tradeBackgroundCenterColor,
      appBar: AppBar(
        scrolledUnderElevation: 0,
        backgroundColor: AppColors.tradeBackgroundCenterColor,
        elevation: 0,
        centerTitle: false,
        title: Obx(() {
          final p = masterController.profile.value;
          final name =
              (p?.nickname.isNotEmpty ?? false)
                  ? p!.nickname
                  : widget.masterCode;
          return Text(
            _isEditMode
                ? TranslationUtils.tr('edit_subscription_edit_copy_settings')
                : TranslationUtils.trArgs('copy_trading_start_copy_to', {
                  'name': name,
                }),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AppTextStyles.screenTitle,
          );
        }),
        leading: Obx(() {
          final s = _step.value;
          return AppSvgBackButton(
            onPressed: () {
              if (_isEditMode) {
                Get.back();
                return;
              }
              if (s == 0) {
                Get.back();
              } else {
                _step.value = 0;
              }
            },
          );
        }),
        actions: [
          IconButton(
            onPressed: () => Get.back(),
            icon: Icon(Icons.close, size: 20.r, color: AppColors.textPrimary),
          ),
          SizedBox(width: 4.w),
        ],
      ),
      body: Obx(() {
        final selectedPlan = _selectedPlan.value;
        final sub = controller;

        if (masterController.isLoading.value &&
            masterController.profile.value == null) {
          return Center(child: CircularProgressIndicator());
        }
        if (masterController.errorMessage.value.isNotEmpty &&
            masterController.profile.value == null) {
          return _ErrorState(
            message: masterController.errorMessage.value,
            onRetry: () => masterController.loadProfile(showLoading: true),
          );
        }

        final profile = masterController.profile.value;
        final plans = profile?.plans ?? <CopyTradingPlan>[];
        final effectivePlan = selectedPlan;

        if (_isEditMode) {
          return Obx(() {
            if (_editLoading.value) {
              return Center(child: CircularProgressIndicator());
            }
            if (_editLoadError.value.isNotEmpty) {
              return _ErrorState(
                message: _editLoadError.value,
                onRetry: () => _loadEditSubscription(),
              );
            }
            return Column(
              children: [
                Expanded(
                  child: _buildSubscribeBody(
                    plans: plans,
                    effectivePlan: effectivePlan,
                    sub: sub,
                    effectiveStep: 1,
                    isEditMode: true,
                  ),
                ),
                Obx(() {
                  final loading =
                      (controller?.isLoading.value ?? false) ||
                      _editLoading.value;
                  return _BottomBar(
                    isLoading: loading,
                    step: _step,
                    isEditMode: _isEditMode,
                    onNext: () {},
                    onSubscribe: _onSubscribePressed,
                    submitBlocked: controller?.safetyLoading.value ?? false,
                  );
                }),
              ],
            );
          });
        }

        return Column(
          children: [
            Expanded(
              child: Obx(() {
                final s = _step.value;
                return _buildSubscribeBody(
                  plans: plans,
                  effectivePlan: effectivePlan,
                  sub: sub,
                  effectiveStep: s,
                  isEditMode: false,
                );
              }),
            ),
            Obx(() {
              final loading =
                  (controller?.isLoading.value ?? false) || _editLoading.value;
              final current = controller;
              final safety = current?.safety.value ?? CopierSafetySettings.none;
              final submitBlocked =
                  current != null &&
                  (current.safetyLoading.value ||
                      safety.kycRequired ||
                      (safety.termsRequired && !current.termsAccepted.value));
              return _BottomBar(
                isLoading: loading,
                step: _step,
                isEditMode: _isEditMode,
                submitBlocked: submitBlocked,
                onNext: () {
                  final plan = _selectedPlan.value;
                  final sub = controller;
                  if (plan == null) {
                    final msg = TranslationUtils.tr('pmam_select_a_plan');
                    if (sub != null) sub.errorMessage.value = msg;
                    _showTopError(msg);
                    return;
                  }
                  final acc = sub?.selectedAccount.value;
                  if (sub == null || acc == null) {
                    final msg = TranslationUtils.tr(
                      'copy_trading_select_an_account',
                    );
                    if (sub != null) sub.errorMessage.value = msg;
                    _showTopError(msg);
                    return;
                  }
                  if (plan.minimumCapital > 0 &&
                      acc.equity < plan.minimumCapital) {
                    sub.errorMessage.value = TranslationUtils.trArgs(
                      'copy_trading_account_equity_below_minimum',
                      {'amount': '${plan.minimumCapital}'},
                    );
                    _showTopError(sub.errorMessage.value);
                    return;
                  }
                  sub.errorMessage.value = '';
                  // Pre-fill investment amount from selected account equity on step 2
                  if (acc.equity > 0) {
                    _investmentCtrl.text = acc.equity.toStringAsFixed(2);
                  } else {
                    _investmentCtrl.text = '';
                  }
                  // Doc 5.1: re-fetch add-ons each time step 2 opens.
                  sub.loadPurchaseOptions();
                  sub.loadSafetySettings();
                  _step.value = 1;
                },
                onSubscribe: _onSubscribePressed,
              );
            }),
          ],
        );
      }),
    );
  }

  Widget _buildSubscribeBody({
    required List<CopyTradingPlan> plans,
    required CopyTradingPlan? effectivePlan,
    required CopyTradingSubscribeController? sub,
    required int effectiveStep,
    required bool isEditMode,
  }) {
    return ListView(
      padding: EdgeInsetsDirectional.fromSTEB(16.w, 10.h, 16.w, 22.h),
      children: [
        if (effectiveStep == 0) ...[
          _PlanPickerCard(
            plans: plans.isNotEmpty ? plans : [widget.plan],
            selectedPlan: effectivePlan,
            onPlanChanged: (p) {
              _selectedPlan.value = p;
              _step.value = 0;
              _investmentCtrl.text = '';
              _fixedLotCtrl.text = '';
              _tpCtrl.text = '';
              _slCtrl.text = '';
              _maxDrawdownCtrl.text = '';
              _dailyLossCtrl.text = '';
              _equityFloorCtrl.text = '';
              _multiplierCtrl.text = '';
              _customMultiplier.value = false;
              _ensureSubscribeController(p.planId);
            },
          ),
          if (effectivePlan != null) ...[
            SizedBox(height: 12.h),
            _PlanInfoCard(plan: effectivePlan),
            SizedBox(height: 12.h),
            _AccountPickerCard(
              controller: controller,
              minCapital: effectivePlan.minimumCapital,
            ),
          ] else ...[
            SizedBox(height: 12.h),
            _Card(
              child: Text(
                TranslationUtils.tr(
                  'subscribe_to_plan_screen_select_plan_to_view_eligible_accounts',
                ),
                style: AppTextStyles.cardSubtitle,
              ),
            ),
          ],
          SizedBox(height: 90.h),
        ] else ...[
          if (effectivePlan != null && sub != null) ...[
            if (isEditMode && widget.editSubscription != null) ...[
              _EditSubscriptionSummaryCard(
                item: widget.editSubscription!,
                plan: effectivePlan,
              ),
              SizedBox(height: 12.h),
            ] else ...[
              Obx(
                () => _InvestmentCard(
                  investmentCtrl: _investmentCtrl,
                  minCapital: effectivePlan.minimumCapital,
                  currency: sub.selectedAccount.value?.currency ?? 'USD',
                  onQuickFill: (value) => _investmentCtrl.text = value,
                ),
              ),
              SizedBox(height: 12.h),
              _AddonCard(controller: sub),
            ],
            _CopySettingsCard(
              controller: sub,
              fixedLotCtrl: _fixedLotCtrl,
              multiplierOnlyCtrl: _multiplierOnlyCtrl,
              mirrorRatioCtrl: _mirrorRatioCtrl,
              riskPercentCtrl: _riskPercentCtrl,
              riskSlPipsCtrl: _riskSlPipsCtrl,
              dynamicDdCtrl: _dynamicDdCtrl,
              dynamicReduceCtrl: _dynamicReduceCtrl,
              fixedRatioProfitStepCtrl: _fixedRatioProfitStepCtrl,
              fixedRatioLotStepCtrl: _fixedRatioLotStepCtrl,
            ),
            SizedBox(height: 12.h),
            _AdvancedSettingsCard(
              controller: sub,
              tpCtrl: _tpCtrl,
              slCtrl: _slCtrl,
              customMultiplier: _customMultiplier,
              multiplierCtrl: _multiplierCtrl,
              onMultiplierPreset: (v) {
                sub.lotMultiplier.value = v;
                _multiplierCtrl.text = '';
                _customMultiplier.value = false;
              },
              onMultiplierCustom: () {
                _customMultiplier.value = true;
                if (sub.lotMultiplier.value > 0) {
                  _multiplierCtrl.text = sub.lotMultiplier.value.toString();
                }
              },
              onTpPreset: (v) {
                _tpCtrl.text = v.toString();
                final sub = controller;
                if (sub == null) return;
                if (sub.slTpMode.value == 'pip') {
                  sub.takeProfitPips.value = v.toDouble();
                } else {
                  sub.takeProfitDollar.value = v.toDouble();
                }
              },
              onSlPreset: (v) {
                _slCtrl.text = v.toString();
                final sub = controller;
                if (sub == null) return;
                if (sub.slTpMode.value == 'pip') {
                  sub.stopLossPips.value = v.toDouble();
                } else {
                  sub.stopLossDollar.value = v.toDouble();
                }
              },
            ),
            SizedBox(height: 12.h),
            _LossLimitsCard(
              controller: sub,
              maxDrawdownCtrl: _maxDrawdownCtrl,
              dailyLossCtrl: _dailyLossCtrl,
              equityFloorCtrl: _equityFloorCtrl,
              investmentCtrl: isEditMode ? null : _investmentCtrl,
              fixedInvestment:
                  isEditMode ? widget.editSubscription?.capitalAmount : null,
            ),
            SizedBox(height: 12.h),
            if (!isEditMode) _TermsAndKycCard(controller: sub),
            Obx(() {
              final err = sub.errorMessage.value;
              if (err.isEmpty) return const SizedBox.shrink();
              return Padding(
                padding: EdgeInsets.only(bottom: 10.h),
                child: Text(err, style: AppTextStyles.error),
              );
            }),
            SizedBox(height: 90.h),
          ] else ...[
            _Card(
              child: Text(
                TranslationUtils.tr(
                  'subscribe_to_plan_screen_please_go_back_and_select_plan',
                ),
                style: AppTextStyles.cardSubtitle,
              ),
            ),
            SizedBox(height: 90.h),
          ],
        ],
      ],
    );
  }

  Future<void> _onSubscribePressed() async {
    final plan = _selectedPlan.value;
    final sub = controller;
    if (plan == null || sub == null) return;

    if (_isEditMode) {
      final item = widget.editSubscription;
      if (item == null) return;
    } else {
      final acc = sub.selectedAccount.value;
      if (acc == null) {
        sub.errorMessage.value = TranslationUtils.tr(
          'copy_trading_select_an_account',
        );
        _showTopError(sub.errorMessage.value);
        _step.value = 0;
        return;
      }
      if (plan.minimumCapital > 0 && acc.equity < plan.minimumCapital) {
        sub.errorMessage.value = TranslationUtils.trArgs(
          'copy_trading_account_equity_below_minimum',
          {'amount': '${plan.minimumCapital}'},
        );
        _showTopError(sub.errorMessage.value);
        _step.value = 0;
        return;
      }

      final investment = num.tryParse(_investmentCtrl.text.trim()) ?? 0;
      if (investment <= 0) {
        sub.errorMessage.value = TranslationUtils.tr(
          'copy_trading_enter_valid_investment_amount',
        );
        _showTopError(sub.errorMessage.value);
        return;
      }
      if (plan.minimumCapital > 0 && investment < plan.minimumCapital) {
        sub.errorMessage.value = TranslationUtils.trArgs(
          'copy_trading_minimum_investment_is',
          {'amount': '${plan.minimumCapital}'},
        );
        _showTopError(sub.errorMessage.value);
        return;
      }
      if (acc.equity > 0 && investment > acc.equity) {
        sub.errorMessage.value = TranslationUtils.trArgs(
          'copy_trading_investment_cannot_exceed_equity',
          {'amount': '${acc.equity}'},
        );
        _showTopError(sub.errorMessage.value);
        return;
      }
    }

    // Validate/assign method-specific fields (same rules as subscribe)
    switch (sub.sizingMethod.value) {
      case 'fixed':
        final fixedLot = double.tryParse(_fixedLotCtrl.text.trim());
        if (fixedLot == null || fixedLot <= 0) {
          sub.errorMessage.value = TranslationUtils.tr(
            'edit_subscription_enter_valid_fixed_lot',
          );
          _showTopError(sub.errorMessage.value);
          return;
        }
        sub.fixedLotSize.value = fixedLot;
        break;
      case 'multiplier_only':
        break;
      case 'mirror_ratio':
        final r = double.tryParse(_mirrorRatioCtrl.text.trim());
        if (r == null || r <= 0) {
          sub.errorMessage.value = TranslationUtils.tr(
            'edit_subscription_enter_valid_ratio',
          );
          _showTopError(sub.errorMessage.value);
          return;
        }
        sub.mirrorRatio.value = r;
        break;
      case 'percentage_risk':
        final rp = double.tryParse(_riskPercentCtrl.text.trim());
        if (rp == null || rp <= 0) {
          sub.errorMessage.value = TranslationUtils.tr(
            'copy_trading_enter_valid_risk_percent',
          );
          _showTopError(sub.errorMessage.value);
          return;
        }
        sub.percentageRisk.value = rp;
        break;
      case 'dynamic_lot':
        final dd = double.tryParse(_dynamicDdCtrl.text.trim());
        final rr = double.tryParse(_dynamicReduceCtrl.text.trim());
        if (dd != null && dd > 0) sub.dynamicDrawdownThreshold.value = dd;
        if (rr != null && rr > 0) sub.dynamicReductionRatio.value = rr;
        break;
      case 'fixed_ratio':
        final ps = double.tryParse(_fixedRatioProfitStepCtrl.text.trim());
        final ls = double.tryParse(_fixedRatioLotStepCtrl.text.trim());
        if (ps != null && ps > 0) sub.fixedRatioProfitStep.value = ps;
        if (ls != null && ls > 0) sub.fixedRatioLotStep.value = ls;
        break;
      default:
        break;
    }

    if (sub.copyingMethod.value == 'proportional') {
      if (_customMultiplier.value) {
        final m = double.tryParse(_multiplierCtrl.text.trim());
        if (m == null || m <= 0) {
          sub.errorMessage.value = TranslationUtils.tr(
            'copy_trading_enter_valid_lot_multiplier',
          );
          _showTopError(sub.errorMessage.value);
          return;
        }
        sub.lotMultiplier.value = m;
      }
    }

    if (sub.overridesSlTp.value) {
      final tp = double.tryParse(_tpCtrl.text.trim());
      final sl = double.tryParse(_slCtrl.text.trim());
      if (tp == null || tp <= 0 || sl == null || sl <= 0) {
        sub.errorMessage.value = TranslationUtils.tr(
          'copy_trading_enter_valid_tp_sl_values',
        );
        _showTopError(sub.errorMessage.value);
        return;
      }
      if (sub.slTpMode.value == 'pip') {
        sub.takeProfitPips.value = tp;
        sub.stopLossPips.value = sl;
      } else {
        sub.takeProfitDollar.value = tp;
        sub.stopLossDollar.value = sl;
      }
    }

    if (_isEditMode) {
      if (!_validateLossLimits(sub)) return;
      final item = widget.editSubscription!;
      final res = await sub.updateSubscription(subscriptionId: item.id);
      if (res.success) {
        if (Get.isRegistered<CopyTradingHubController>()) {
          await Get.find<CopyTradingHubController>().refreshAll(
            showLoading: false,
          );
        }
        if (Get.isRegistered<CopyTradingCopierSubscriptionsController>(
          tag: 'copytrading:my_copies',
        )) {
          await Get.find<CopyTradingCopierSubscriptionsController>(
            tag: 'copytrading:my_copies',
          ).load(showLoading: false);
        }
        if (Get.isRegistered<CopyTradingCopierSubscriptionsController>(
          tag: 'copytrading:my_investments',
        )) {
          await Get.find<CopyTradingCopierSubscriptionsController>(
            tag: 'copytrading:my_investments',
          ).load(showLoading: false);
        }
        if (mounted) {
          Get.back();
          _showTopSuccess(
            title: TranslationUtils.tr('copy_trading_updated'),
            message:
                res.message ??
                TranslationUtils.tr('copy_trading_copy_settings_saved'),
          );
        }
      } else {
        sub.errorMessage.value = res.message ?? sub.errorMessage.value;
        _showTopError(sub.errorMessage.value);
      }
      return;
    }

    final investmentAmount = num.tryParse(_investmentCtrl.text.trim()) ?? 0;
    if (!_validateLossLimits(sub, investment: investmentAmount)) return;
    if (!_checkTermsAndKyc(sub)) return;

    final shortage = sub.addonShortage;
    if (shortage > 0) {
      sub.errorMessage.value = TranslationUtils.trArgs('pmam_wallet_shortage', {
        'amount': shortage.toStringAsFixed(2),
      });
      _showTopError(sub.errorMessage.value);
      return;
    }

    final res = await sub.subscribe(investmentAmount: investmentAmount);
    if (res.success) {
      var message =
          res.message ??
          TranslationUtils.tr('copy_trading_successfully_subscribed');
      final purchase = sub.lastPurchase;
      if (purchase != null) {
        double money(dynamic v) => double.tryParse('${v ?? ''}') ?? 0;
        message +=
            '\n${TranslationUtils.trArgs('pmam_addon_purchased', {'name': (purchase['option_name'] ?? '').toString(), 'amount': money(purchase['amount']).toStringAsFixed(2), 'wallet': money(purchase['wallet_balance_after']).toStringAsFixed(2)})}';
        if (Get.isRegistered<WalletController>()) {
          Get.find<WalletController>().fetchWalletData();
        }
      }
      if (Get.isRegistered<CopyTradingHubController>()) {
        await Get.find<CopyTradingHubController>().refreshAll(
          showLoading: false,
        );
      }
      if (mounted) {
        Get.back();
        _showTopSuccess(
          title: TranslationUtils.tr('copy_trading_subscribed'),
          message: message,
        );
      }
    } else {
      // subscribe() already filled errorMessage (server text, or the add-on
      // price-changed / unavailable message).
      _showTopError(sub.errorMessage.value);
    }
  }
}

/// `20.0` → `20`, `2.5` → `2.5`.
String _fmtNum(num v) =>
    v == v.roundToDouble() ? v.toInt().toString() : v.toString();

/// Copier loss limits (TSK-0216). Inputs only when the broker allows the
/// client to set them; otherwise the broker limits as read-only text.
class _LossLimitsCard extends StatelessWidget {
  final CopyTradingSubscribeController controller;
  final TextEditingController maxDrawdownCtrl;
  final TextEditingController dailyLossCtrl;
  final TextEditingController equityFloorCtrl;

  /// Start Copy: the live investment field (equity floor is a % of it).
  final TextEditingController? investmentCtrl;

  /// Edit: the subscription's capital.
  final num? fixedInvestment;

  const _LossLimitsCard({
    required this.controller,
    required this.maxDrawdownCtrl,
    required this.dailyLossCtrl,
    required this.equityFloorCtrl,
    this.investmentCtrl,
    this.fixedInvestment,
  });

  String _pct(double v) =>
      v > 0 ? '${_fmtNum(v)}%' : TranslationUtils.tr('copy_trading_none');

  String _usd(double v) =>
      v > 0
          ? '\$${v.toStringAsFixed(2)}'
          : TranslationUtils.tr('copy_trading_none');

  /// "Broker default: 20% · Max 50%" (web: loss_limit_default_value + loss_limit_cap).
  String _hint(String def, String? extra) {
    final base = TranslationUtils.trArgs('copy_trading_broker_default', {
      'value': def,
    });
    return extra == null ? base : '$base · $extra';
  }

  String? _capText(double cap) =>
      cap > 0
          ? TranslationUtils.trArgs('copy_trading_loss_limit_cap', {
            'cap': _fmtNum(cap),
          })
          : null;

  Widget _field(
    String label,
    TextEditingController ctrl,
    String hint, {
    bool usd = false,
  }) {
    return Padding(
      padding: EdgeInsets.only(top: 10.h),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          LabeledAppTextField(
            label: label,
            controller: ctrl,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            hintText: TranslationUtils.tr('copy_trading_optional'),
            inputFormatters: [
              FilteringTextInputFormatter.allow(RegExp(r'[0-9.]')),
              const SingleDecimalTextFormatter(),
            ],
            prefixIcon:
                usd
                    ? Padding(
                      padding: EdgeInsets.zero,
                      child: Text(r'$', style: AppTextStyles.input),
                    )
                    : null,
          ),
          SizedBox(height: 4.h),
          Text(hint, style: AppTextStyles.caption),
        ],
      ),
    );
  }

  Widget _content(num investment) {
    return Obx(() {
      final s = controller.safety.value;
      final title = Text(
        TranslationUtils.tr('copy_trading_loss_limits'),
        style: AppTextStyles.bodyText.copyWith(
          fontSize: 13.sp,
          fontWeight: FontWeight.w800,
          color: AppColors.textPrimary,
        ),
      );
      if (controller.safetyLoading.value) {
        return _Card(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              title,
              Padding(
                padding: EdgeInsets.all(12.r),
                child: const Center(child: CircularProgressIndicator()),
              ),
            ],
          ),
        );
      }
      if (controller.safetyError.value.isNotEmpty) {
        return _Card(
          child: _InlineError(
            message: controller.safetyError.value,
            onRetry: controller.loadSafetySettings,
          ),
        );
      }
      final floorDefault =
          investment > 0 && s.defaultEquityFloorPct > 0
              ? _usd(s.equityFloorDefaultUsd(investment))
              : _pct(s.defaultEquityFloorPct);
      final floorMin =
          s.equityFloorPctMin > 0
              ? TranslationUtils.trArgs('copy_trading_loss_limit_floor_min', {
                'min': _usd(s.equityFloorMinUsd(investment)),
                'pct': _fmtNum(s.equityFloorPctMin),
              })
              : null;
      final note = Text(
        TranslationUtils.tr('copy_trading_loss_limits_note'),
        style: AppTextStyles.caption,
      );

      if (!s.lossLimitsAllowed) {
        return _Card(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              title,
              SizedBox(height: 8.h),
              Text(
                TranslationUtils.tr('copy_trading_loss_limits_set_by_broker'),
                style: AppTextStyles.cardSubtitle,
              ),
              SizedBox(height: 6.h),
              Text(
                TranslationUtils.trArgs('copy_trading_broker_limits', {
                  'dd': _pct(s.defaultMaxDrawdownPct),
                  'daily': _pct(s.defaultDailyLossPct),
                  'floor': floorDefault,
                }),
                style: AppTextStyles.caption,
              ),
              SizedBox(height: 6.h),
              note,
            ],
          ),
        );
      }
      return _Card(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            title,
            _field(
              TranslationUtils.tr('copy_trading_max_drawdown_pct'),
              maxDrawdownCtrl,
              _hint(
                _pct(s.defaultMaxDrawdownPct),
                _capText(s.maxDrawdownPctMax),
              ),
            ),
            _field(
              TranslationUtils.tr('copy_trading_daily_loss_pct'),
              dailyLossCtrl,
              _hint(_pct(s.defaultDailyLossPct), _capText(s.dailyLossPctMax)),
            ),
            _field(
              TranslationUtils.tr('copy_trading_equity_floor_usd'),
              equityFloorCtrl,
              _hint(floorDefault, floorMin),
              usd: true,
            ),
            SizedBox(height: 10.h),
            note,
          ],
        ),
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final ctrl = investmentCtrl;
    if (ctrl == null) return _content(fixedInvestment ?? 0);
    return ValueListenableBuilder<TextEditingValue>(
      valueListenable: ctrl,
      builder: (_, value, __) => _content(num.tryParse(value.text.trim()) ?? 0),
    );
  }
}

/// Terms + risk checkbox (when the broker requires it) and the KYC block.
/// Subscribe stays disabled until both are satisfied.
class _TermsAndKycCard extends StatelessWidget {
  final CopyTradingSubscribeController controller;
  const _TermsAndKycCard({required this.controller});

  @override
  Widget build(BuildContext context) {
    return Obx(() {
      final s = controller.safety.value;
      if (controller.safetyLoading.value ||
          (!s.termsRequired && !s.kycRequired)) {
        return const SizedBox.shrink();
      }
      return Padding(
        padding: EdgeInsets.only(bottom: 12.h),
        child: _Card(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (s.kycRequired) ...[
                Text(
                  TranslationUtils.tr('copy_trading_kyc_required'),
                  style: AppTextStyles.error,
                ),
                TextButton(
                  style: TextButton.styleFrom(padding: EdgeInsets.zero),
                  onPressed: () async {
                    await Get.toNamed(AppPages.COMPLIANCE_WIZARD);
                    controller.loadSafetySettings();
                  },
                  child: Text(
                    TranslationUtils.tr('copy_trading_complete_kyc'),
                    style: AppTextStyles.bodyText.copyWith(
                      fontSize: 12.sp,
                      fontWeight: FontWeight.w700,
                      color: AppColors.primary,
                    ),
                  ),
                ),
              ],
              if (s.termsRequired) ...[
                InkWell(
                  onTap: () => controller.termsAccepted.toggle(),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SizedBox(
                        width: 24.r,
                        height: 24.r,
                        child: Checkbox(
                          value: controller.termsAccepted.value,
                          activeColor: AppColors.brandPrimary,
                          materialTapTargetSize:
                              MaterialTapTargetSize.shrinkWrap,
                          onChanged:
                              (v) =>
                                  controller.termsAccepted.value = v ?? false,
                        ),
                      ),
                      SizedBox(width: 8.w),
                      Expanded(
                        child: Padding(
                          padding: EdgeInsets.only(top: 3.h),
                          child: Text(
                            TranslationUtils.tr('copy_trading_terms_accept'),
                            style: AppTextStyles.bodyText.copyWith(
                              fontSize: 12.sp,
                              color: AppColors.textPrimary,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
      );
    });
  }
}

/// Optional paid add-on (doc 5.1/5.2). Hidden when the server disables
/// add-ons; the fee comes from the wallet and is not refunded on stop.
class _AddonCard extends StatelessWidget {
  final CopyTradingSubscribeController controller;
  const _AddonCard({required this.controller});

  @override
  Widget build(BuildContext context) {
    return Obx(() {
      final addons = controller.addons.value;
      final shortage = controller.addonShortage;
      if (!addons.isAvailable) return const SizedBox.shrink();
      return Padding(
        padding: EdgeInsets.only(bottom: 12.h),
        child: _Card(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                TranslationUtils.tr('pmam_addon_label'),
                style: AppTextStyles.label.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
              SizedBox(height: 10.h),
              AppSelectField<int>(
                value: controller.selectedAddonId.value,
                hint: TranslationUtils.tr('pmam_addon_none'),
                sheetTitle: TranslationUtils.tr('pmam_addon_label'),
                backgroundColor: AppColors.card,
                valueEquals: (a, b) => a == b,
                options: [
                  AppSelectOption<int>(
                    value: 0,
                    title: TranslationUtils.tr('pmam_addon_none'),
                  ),
                  ...addons.options.map(
                    (o) => AppSelectOption<int>(
                      value: o.id,
                      title: '${o.name} — \$${o.feeInUsd.toStringAsFixed(2)}',
                      subtitle: o.description.isEmpty ? null : o.description,
                    ),
                  ),
                ],
                onChanged: (val) => controller.selectAddon(val ?? 0),
              ),
              SizedBox(height: 6.h),
              Text(
                TranslationUtils.trArgs('pmam_wallet_balance', {
                  'amount': addons.walletBalance.toStringAsFixed(2),
                }),
                style: AppTextStyles.caption,
              ),
              SizedBox(height: 4.h),
              Text(
                TranslationUtils.tr('copy_trading_addon_not_refunded'),
                style: AppTextStyles.caption,
              ),
              if (shortage > 0) ...[
                SizedBox(height: 10.h),
                Text(
                  TranslationUtils.trArgs('pmam_wallet_shortage', {
                    'amount': shortage.toStringAsFixed(2),
                  }),
                  style: AppTextStyles.error,
                ),
                TextButton(
                  // Same target as PAMM: the Wallet screen. Reload the
                  // add-ons on return so the new wallet balance shows here.
                  onPressed: () async {
                    await Get.toNamed(AppPages.WALLET);
                    controller.loadPurchaseOptions();
                  },
                  child: Text(
                    TranslationUtils.tr('pmam_deposit_to_wallet'),
                    style: AppTextStyles.bodyText.copyWith(
                      fontSize: 12.sp,
                      fontWeight: FontWeight.w700,
                      color: AppColors.primary,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      );
    });
  }
}

class _EditSubscriptionSummaryCard extends StatelessWidget {
  final CopierSubscriptionItem item;
  final CopyTradingPlan plan;
  const _EditSubscriptionSummaryCard({required this.item, required this.plan});

  @override
  Widget build(BuildContext context) {
    return _Card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            TranslationUtils.tr('subscribe_to_plan_screen_plan_account'),
            style: AppTextStyles.bodyText.copyWith(
              fontSize: 13.sp,
              fontWeight: FontWeight.w800,
              color: AppColors.textPrimary,
            ),
          ),
          SizedBox(height: 10.h),
          Text(plan.planName, style: AppTextStyles.black14600),
          SizedBox(height: 6.h),
          Text(
            TranslationUtils.trArgs('copy_trading_account_value', {
              'value': item.accountNumber,
            }),
            style: AppTextStyles.caption,
          ),
          SizedBox(height: 4.h),
          Text(
            TranslationUtils.trArgs('copy_trading_capital_value', {
              'value': '\$${item.capitalAmount.toStringAsFixed(2)}',
            }),
            style: AppTextStyles.caption,
          ),
        ],
      ),
    );
  }
}

class _PlanPickerCard extends StatelessWidget {
  final List<CopyTradingPlan> plans;
  final CopyTradingPlan? selectedPlan;
  final ValueChanged<CopyTradingPlan> onPlanChanged;
  const _PlanPickerCard({
    required this.plans,
    required this.selectedPlan,
    required this.onPlanChanged,
  });

  @override
  Widget build(BuildContext context) {
    return _Card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            TranslationUtils.tr('subscribe_to_plan_screen_select_plan'),
            style: AppTextStyles.label.copyWith(fontWeight: FontWeight.w600),
          ),
          SizedBox(height: 10.h),
          _PlanDropdown(
            plans: plans,
            selected: selectedPlan,
            onChanged: onPlanChanged,
          ),
        ],
      ),
    );
  }
}

class _AccountPickerCard extends StatelessWidget {
  final CopyTradingSubscribeController? controller;
  final num minCapital;
  const _AccountPickerCard({
    required this.controller,
    required this.minCapital,
  });

  @override
  Widget build(BuildContext context) {
    return _Card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            TranslationUtils.tr(
              'subscribe_to_plan_screen_select_your_trading_account',
            ),
            style: AppTextStyles.label.copyWith(fontWeight: FontWeight.w600),
          ),
          SizedBox(height: 10.h),
          if (controller == null)
            Text(
              TranslationUtils.tr('subscribe_to_plan_screen_select_plan_first'),
              style: AppTextStyles.cardSubtitle,
            )
          else
            Obx(() {
              final c = controller!;
              if (c.isLoading.value && c.eligibleAccounts.isEmpty) {
                return Center(
                  child: Padding(
                    padding: EdgeInsets.all(12),
                    child: CircularProgressIndicator(),
                  ),
                );
              }
              if (c.errorMessage.value.isNotEmpty &&
                  c.eligibleAccounts.isEmpty) {
                return _InlineError(
                  message: c.errorMessage.value,
                  onRetry: () => c.loadEligibleAccounts(showLoading: true),
                );
              }
              return Column(
                children: [
                  _AccountListPicker(
                    accounts: c.eligibleAccounts,
                    selected: c.selectedAccount.value,
                    minCapital: minCapital,
                    onChanged: (a) => c.selectedAccount.value = a,
                  ),
                  if (c.eligibleAccounts.isEmpty &&
                      c.errorMessage.value.isEmpty)
                    Padding(
                      padding: EdgeInsets.only(top: 6.h),
                      child: Text(
                        TranslationUtils.tr(
                          'subscribe_to_plan_screen_no_eligible_accounts_found',
                        ),
                        style: AppTextStyles.cardSubtitle,
                      ),
                    ),
                ],
              );
            }),
        ],
      ),
    );
  }
}

class _CopySettingsCard extends StatelessWidget {
  final CopyTradingSubscribeController controller;
  final TextEditingController fixedLotCtrl;
  final TextEditingController multiplierOnlyCtrl;
  final TextEditingController mirrorRatioCtrl;
  final TextEditingController riskPercentCtrl;
  final TextEditingController riskSlPipsCtrl;
  final TextEditingController dynamicDdCtrl;
  final TextEditingController dynamicReduceCtrl;
  final TextEditingController fixedRatioProfitStepCtrl;
  final TextEditingController fixedRatioLotStepCtrl;

  const _CopySettingsCard({
    required this.controller,
    required this.fixedLotCtrl,
    required this.multiplierOnlyCtrl,
    required this.mirrorRatioCtrl,
    required this.riskPercentCtrl,
    required this.riskSlPipsCtrl,
    required this.dynamicDdCtrl,
    required this.dynamicReduceCtrl,
    required this.fixedRatioProfitStepCtrl,
    required this.fixedRatioLotStepCtrl,
  });

  @override
  Widget build(BuildContext context) {
    return _Card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            TranslationUtils.tr('subscribe_to_plan_screen_copy_settings'),
            style: AppTextStyles.bodyText.copyWith(
              fontSize: 13.sp,
              fontWeight: FontWeight.w800,
              color: AppColors.textPrimary,
            ),
          ),
          SizedBox(height: 10.h),
          Obx(() {
            final method = controller.sizingMethod.value;
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _SelectTile(
                  value: method,
                  items: [
                    _SelectItem(
                      value: 'fixed',
                      label: TranslationUtils.tr(
                        'copy_trading_sizing_fixed_lot',
                      ),
                    ),
                    _SelectItem(
                      value: 'proportional_equity',
                      label: TranslationUtils.tr(
                        'copy_trading_sizing_equity_based',
                      ),
                    ),
                    _SelectItem(
                      value: 'proportional_balance',
                      label: TranslationUtils.tr(
                        'copy_trading_sizing_balance_based',
                      ),
                    ),
                    _SelectItem(
                      value: 'multiplier_only',
                      label: TranslationUtils.tr(
                        'copy_trading_sizing_multiplier',
                      ),
                    ),
                  ],
                  onChanged: (v) {
                    controller.sizingMethod.value = v;
                    controller.copyingMethod.value =
                        v == 'fixed' ? 'fixed' : 'proportional';
                  },
                ),
                SizedBox(height: 8.h),
                _MethodHelpText(method: method),
                if (method == 'fixed') ...[
                  SizedBox(height: 12.h),
                  LabeledAppTextField(
                    label: TranslationUtils.tr(
                      'edit_subscription_fixed_lot_size_required',
                    ),
                    controller: fixedLotCtrl,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    hintText: TranslationUtils.tr(
                      'subscribe_to_plan_screen_10',
                    ),
                    inputFormatters: [
                      FilteringTextInputFormatter.allow(RegExp(r'[0-9.]')),
                      const SingleDecimalTextFormatter(),
                    ],
                  ),
                ],
                // if (method == 'multiplier_only') ...[
                //   SizedBox(height: 12.h),
                //   LabeledAppTextField(
                //     label: 'Multiplier *',
                //     controller: multiplierOnlyCtrl,
                //     keyboardType: const TextInputType.numberWithOptions(decimal: true),
                //     hintText: 'e.g. 2',
                //     inputFormatters: [
                //       FilteringTextInputFormatter.allow(RegExp(r'[0-9.]')),
                //       const SingleDecimalTextFormatter(),
                //     ],
                //   ),
                // ],
                if (method == 'mirror_ratio') ...[
                  SizedBox(height: 12.h),
                  LabeledAppTextField(
                    label: TranslationUtils.tr('copy_trading_ratio_required'),
                    controller: mirrorRatioCtrl,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    hintText: TranslationUtils.tr('edit_subscription_eg_0_5'),
                    inputFormatters: [
                      FilteringTextInputFormatter.allow(RegExp(r'[0-9.]')),
                      const SingleDecimalTextFormatter(),
                    ],
                  ),
                ],
                if (method == 'percentage_risk') ...[
                  SizedBox(height: 12.h),
                  LabeledAppTextField(
                    label: TranslationUtils.tr(
                      'edit_subscription_risk_percent_per_trade',
                    ),
                    controller: riskPercentCtrl,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    hintText: TranslationUtils.tr('subscribe_to_plan_screen'),
                    inputFormatters: [
                      FilteringTextInputFormatter.allow(RegExp(r'[0-9.]')),
                      const SingleDecimalTextFormatter(),
                    ],
                  ),
                  SizedBox(height: 12.h),
                ],
                if (method == 'reverse') ...[
                  SizedBox(height: 12.h),
                  Row(
                    children: [
                      SizedBox(
                        width: 34.w,
                        height: 34.h,
                        child: Obx(() {
                          return Checkbox(
                            value: controller.isReverse.value,
                            onChanged:
                                (v) => controller.isReverse.value = v ?? true,
                          );
                        }),
                      ),
                      Expanded(
                        child: Text(
                          TranslationUtils.tr('subscribe_to_plan_screen_buy'),
                          style: AppTextStyles.black14500,
                        ),
                      ),
                    ],
                  ),
                ],
                if (method == 'dynamic_lot') ...[
                  SizedBox(height: 12.h),
                  LabeledAppTextField(
                    label: TranslationUtils.tr(
                      'edit_subscription_drawdown_threshold',
                    ),
                    controller: dynamicDdCtrl,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    hintText: TranslationUtils.tr('edit_subscription_eg_20'),
                    inputFormatters: [
                      FilteringTextInputFormatter.allow(RegExp(r'[0-9.]')),
                      const SingleDecimalTextFormatter(),
                    ],
                  ),
                  SizedBox(height: 12.h),
                  LabeledAppTextField(
                    label: TranslationUtils.tr(
                      'edit_subscription_reduction_ratio',
                    ),
                    controller: dynamicReduceCtrl,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    hintText: TranslationUtils.tr('edit_subscription_eg_0_5'),
                    inputFormatters: [
                      FilteringTextInputFormatter.allow(RegExp(r'[0-9.]')),
                      const SingleDecimalTextFormatter(),
                    ],
                  ),
                ],
                if (method == 'fixed_ratio') ...[
                  SizedBox(height: 12.h),
                  LabeledAppTextField(
                    label: TranslationUtils.tr(
                      'edit_subscription_profit_milestone',
                    ),
                    controller: fixedRatioProfitStepCtrl,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    hintText: TranslationUtils.tr(
                      'edit_subscription_eg_1000_00',
                    ),
                    inputFormatters: [
                      FilteringTextInputFormatter.allow(RegExp(r'[0-9.]')),
                      const SingleDecimalTextFormatter(),
                    ],
                  ),
                  SizedBox(height: 12.h),
                  LabeledAppTextField(
                    label: TranslationUtils.tr(
                      'edit_subscription_lot_increase_per_milestone',
                    ),
                    controller: fixedRatioLotStepCtrl,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    hintText: TranslationUtils.tr('edit_subscription_eg_0_01'),
                    inputFormatters: [
                      FilteringTextInputFormatter.allow(RegExp(r'[0-9.]')),
                      const SingleDecimalTextFormatter(),
                    ],
                  ),
                ],
              ],
            );
          }),
        ],
      ),
    );
  }
}

class _MethodHelpText extends StatelessWidget {
  final String method;
  const _MethodHelpText({required this.method});

  @override
  Widget build(BuildContext context) {
    String text;
    switch (method) {
      case 'fixed':
        text = TranslationUtils.tr('copy_trading_help_fixed');
        break;
      case 'proportional_equity':
        text = TranslationUtils.tr('copy_trading_help_proportional_equity');
        break;
      case 'proportional_balance':
        text = TranslationUtils.tr('copy_trading_help_proportional_balance');
        break;
      case 'multiplier_only':
        text = TranslationUtils.tr('copy_trading_help_multiplier_only');
        break;
      case 'mirror_ratio':
        text = TranslationUtils.tr('copy_trading_help_mirror_ratio');
        break;
      case 'percentage_risk':
        text = TranslationUtils.tr('copy_trading_help_percentage_risk');
        break;
      case 'reverse':
        text = TranslationUtils.tr('copy_trading_help_reverse');
        break;
      case 'dynamic_lot':
        text = TranslationUtils.tr('copy_trading_help_dynamic_lot');
        break;
      case 'fixed_ratio':
        text = TranslationUtils.tr('copy_trading_help_fixed_ratio');
        break;
      default:
        text = '';
    }
    if (text.isEmpty) return const SizedBox.shrink();
    return Text(text, style: AppTextStyles.caption);
  }
}

class _AdvancedSettingsCard extends StatelessWidget {
  final CopyTradingSubscribeController controller;
  final TextEditingController tpCtrl;
  final TextEditingController slCtrl;
  final RxBool customMultiplier;
  final TextEditingController multiplierCtrl;
  final ValueChanged<double> onMultiplierPreset;
  final VoidCallback onMultiplierCustom;
  final ValueChanged<num> onTpPreset;
  final ValueChanged<num> onSlPreset;
  const _AdvancedSettingsCard({
    required this.controller,
    required this.tpCtrl,
    required this.slCtrl,
    required this.customMultiplier,
    required this.multiplierCtrl,
    required this.onMultiplierPreset,
    required this.onMultiplierCustom,
    required this.onTpPreset,
    required this.onSlPreset,
  });

  @override
  Widget build(BuildContext context) {
    final baseTheme = Theme.of(context);
    return Container(
      padding: EdgeInsets.symmetric(horizontal: 14.w, vertical: 8.h),
      decoration: BoxDecoration(
        color: AppColors.card,
        borderRadius: BorderRadius.circular(14.r),
        border: Border.all(color: AppColors.border.withValues(alpha: 0.15)),
        boxShadow: [
          BoxShadow(
            color: AppColors.border.withValues(alpha: 0.10),
            blurRadius: 16,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Theme(
        data: baseTheme.copyWith(
          dividerColor: Colors.transparent,
          listTileTheme: const ListTileThemeData(
            dense: true,
            visualDensity: VisualDensity.compact,
            minVerticalPadding: 0,
            contentPadding: EdgeInsets.zero,
          ),
        ),
        child: ExpansionTile(
          initiallyExpanded: false,
          tilePadding: EdgeInsets.zero,
          childrenPadding: EdgeInsets.only(top: 4.h),
          title: Text(
            TranslationUtils.tr('subscribe_to_plan_screen_advanced_settings'),
            style: AppTextStyles.black14600,
          ),
          children: [
            Container(
              width: double.infinity,
              padding: EdgeInsets.symmetric(horizontal: 12.w, vertical: 10.h),
              decoration: BoxDecoration(
                color: AppColors.tradeBackgroundCenterColor.withOpacity(0.22),
                borderRadius: BorderRadius.circular(14.r),
                border: Border.all(
                  color: AppColors.border.withValues(alpha: 0.12),
                ),
                boxShadow: [
                  BoxShadow(
                    color: AppColors.border.withValues(alpha: 0.05),
                    blurRadius: 14,
                    offset: const Offset(0, 6),
                  ),
                ],
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Obx(() {
                    final proportional =
                        controller.copyingMethod.value == 'proportional';
                    if (!proportional) return const SizedBox.shrink();
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          TranslationUtils.tr(
                            'edit_subscription_lot_multiplier',
                          ),
                          style: AppTextStyles.caption.copyWith(
                            fontWeight: FontWeight.w600,
                            color: AppColors.textGrey,
                          ),
                        ),
                        SizedBox(height: 8.h),
                        Text(
                          TranslationUtils.tr(
                            'subscribe_to_plan_screen_multiply_master_lot_size',
                          ),
                          style: AppTextStyles.black14500,
                        ),
                        SizedBox(height: 10.h),
                        Wrap(
                          spacing: 8.w,
                          runSpacing: 8.h,
                          children: [
                            _SmallChoiceChip(
                              label: '1x',
                              selected:
                                  !customMultiplier.value &&
                                  controller.lotMultiplier.value == 1,
                              onTap: () => onMultiplierPreset(1),
                            ),
                            _SmallChoiceChip(
                              label: '2x',
                              selected:
                                  !customMultiplier.value &&
                                  controller.lotMultiplier.value == 2,
                              onTap: () => onMultiplierPreset(2),
                            ),
                            _SmallChoiceChip(
                              label: '3x',
                              selected:
                                  !customMultiplier.value &&
                                  controller.lotMultiplier.value == 3,
                              onTap: () => onMultiplierPreset(3),
                            ),
                            _SmallChoiceChip(
                              label: '4x',
                              selected:
                                  !customMultiplier.value &&
                                  controller.lotMultiplier.value == 4,
                              onTap: () => onMultiplierPreset(4),
                            ),
                            _SmallChoiceChip(
                              label: '5x',
                              selected:
                                  !customMultiplier.value &&
                                  controller.lotMultiplier.value == 5,
                              onTap: () => onMultiplierPreset(5),
                            ),
                            _SmallChoiceChip(
                              label: TranslationUtils.tr(
                                'transaction_history_period_custom',
                              ),
                              selected: customMultiplier.value,
                              onTap: onMultiplierCustom,
                            ),
                          ],
                        ),
                        if (customMultiplier.value) ...[
                          SizedBox(height: 10.h),
                          LabeledAppTextField(
                            label: '',
                            controller: multiplierCtrl,
                            keyboardType: const TextInputType.numberWithOptions(
                              decimal: true,
                            ),
                            hintText: TranslationUtils.tr(
                              'subscribe_to_plan_screen',
                            ),
                            inputFormatters: [
                              FilteringTextInputFormatter.allow(
                                RegExp(r'[0-9.]'),
                              ),
                              const SingleDecimalTextFormatter(),
                            ],
                          ),
                        ],
                        SizedBox(height: 6.h),
                        Text(
                          TranslationUtils.trArgs(
                            'copy_trading_master_trades_1_lot',
                            {
                              'multiplier':
                                  customMultiplier.value
                                      ? (multiplierCtrl.text.isEmpty
                                          ? 'x'
                                          : multiplierCtrl.text)
                                      : '${controller.lotMultiplier.value}x',
                            },
                          ),
                          style: AppTextStyles.caption,
                        ),
                        SizedBox(height: 14.h),
                        Divider(
                          color: AppColors.border.withValues(alpha: 0.16),
                          height: 1,
                        ),
                        SizedBox(height: 14.h),
                      ],
                    );
                  }),
                  Row(
                    children: [
                      Text(
                        TranslationUtils.tr(
                          'subscribe_to_plan_screen_per_trade_tp_sl',
                        ),
                        style: AppTextStyles.caption.copyWith(
                          fontWeight: FontWeight.w800,
                          color: AppColors.textPrimary,
                        ),
                      ),
                      const Spacer(),
                      Obx(() {
                        return Row(
                          children: [
                            SizedBox(
                              width: 35.w,
                              height: 35.h,
                              child: Checkbox(
                                value: controller.overridesSlTp.value,
                                onChanged:
                                    (v) =>
                                        controller.overridesSlTp.value =
                                            v ?? false,
                              ),
                            ),
                            Text(
                              TranslationUtils.tr(
                                'subscribe_to_plan_screen_override_master',
                              ),
                              style: AppTextStyles.textButton,
                            ),
                          ],
                        );
                      }),
                    ],
                  ),
                  SizedBox(height: 6.h),
                  Text(
                    TranslationUtils.tr('copy_trading_set_your_own_tp_sl_help'),
                    style: AppTextStyles.caption,
                  ),

                  SizedBox(height: 10.h),
                  Obx(() {
                    final enabled = controller.overridesSlTp.value;
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (!enabled) ...[
                          SizedBox(height: 10.h),
                          Text(
                            TranslationUtils.tr(
                              'subscribe_to_plan_screen_no_tp_sl_configured_by_master',
                            ),
                            style: AppTextStyles.caption,
                          ),
                          SizedBox(height: 10.h),
                          Text(
                            TranslationUtils.tr(
                              'subscribe_to_plan_screen_using_master_tp_sl_enable_override',
                            ),
                            style: AppTextStyles.caption,
                          ),
                        ],

                        if (enabled) ...[
                          Row(
                            children: [
                              _ModeChip(
                                label: TranslationUtils.tr('copy_trading_pip'),
                                selected: controller.slTpMode.value == 'pip',
                                onTap:
                                    enabled
                                        ? () {
                                          controller.slTpMode.value = 'pip';
                                          final tp = num.tryParse(
                                            tpCtrl.text.trim(),
                                          );
                                          final sl = num.tryParse(
                                            slCtrl.text.trim(),
                                          );
                                          if (tp != null)
                                            controller.takeProfitPips.value =
                                                tp.toDouble();
                                          if (sl != null)
                                            controller.stopLossPips.value =
                                                sl.toDouble();
                                        }
                                        : null,
                              ),
                              SizedBox(width: 8.w),
                              _ModeChip(
                                label: r'$ Dollar',
                                selected: controller.slTpMode.value == 'dollar',
                                onTap:
                                    enabled
                                        ? () {
                                          controller.slTpMode.value = 'dollar';
                                          final tp = num.tryParse(
                                            tpCtrl.text.trim(),
                                          );
                                          final sl = num.tryParse(
                                            slCtrl.text.trim(),
                                          );
                                          if (tp != null)
                                            controller.takeProfitDollar.value =
                                                tp.toDouble();
                                          if (sl != null)
                                            controller.stopLossDollar.value =
                                                sl.toDouble();
                                        }
                                        : null,
                              ),
                            ],
                          ),
                          SizedBox(height: 12.h),

                          Row(
                            children: [
                              Expanded(
                                child: Wrap(
                                  spacing: 6.w,
                                  runSpacing: 6.h,
                                  children:
                                      (controller.slTpMode.value == 'pip'
                                              ? [5, 10, 15]
                                              : [5, 10, 20])
                                          .map(
                                            (v) => _MiniPresetChip(
                                              selected:
                                                  controller.slTpMode.value ==
                                                          'pip'
                                                      ? v ==
                                                          controller
                                                              .takeProfitPips
                                                              .value
                                                      : v ==
                                                          controller
                                                              .takeProfitDollar
                                                              .value,
                                              label:
                                                  controller.slTpMode.value ==
                                                          'pip'
                                                      ? '$v'
                                                      : r'$'
                                                          '$v',
                                              onTap: () => onTpPreset(v),
                                            ),
                                          )
                                          .toList(),
                                ),
                              ),
                              SizedBox(width: 10.w),
                              Expanded(
                                child: Wrap(
                                  spacing: 6.w,
                                  runSpacing: 6.h,
                                  children:
                                      (controller.slTpMode.value == 'pip'
                                              ? [5, 10, 15]
                                              : [5, 10, 20])
                                          .map(
                                            (v) => _MiniPresetChip(
                                              label:
                                                  controller.slTpMode.value ==
                                                          'pip'
                                                      ? '$v'
                                                      : r'$'
                                                          '$v',
                                              onTap: () => onSlPreset(v),
                                              selected:
                                                  controller.slTpMode.value ==
                                                          'pip'
                                                      ? v ==
                                                          controller
                                                              .stopLossPips
                                                              .value
                                                      : v ==
                                                          controller
                                                              .stopLossDollar
                                                              .value,
                                            ),
                                          )
                                          .toList(),
                                ),
                              ),
                            ],
                          ),
                          SizedBox(height: 10.h),
                          Row(
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      controller.slTpMode.value == 'pip'
                                          ? TranslationUtils.tr(
                                            'copy_trading_take_profit_pips',
                                          )
                                          : TranslationUtils.tr(
                                            'copy_trading_take_profit_dollar',
                                          ),
                                      style: AppTextStyles.caption,
                                    ),
                                    SizedBox(height: 6.h),
                                    LabeledAppTextField(
                                      label: '',
                                      controller: tpCtrl,
                                      keyboardType:
                                          const TextInputType.numberWithOptions(
                                            decimal: true,
                                          ),
                                      hintText:
                                          enabled
                                              ? (controller.slTpMode.value ==
                                                      'pip'
                                                  ? TranslationUtils.tr(
                                                    'copy_trading_eg_15_50',
                                                  )
                                                  : TranslationUtils.tr(
                                                    'copy_trading_eg_25_00',
                                                  ))
                                              : TranslationUtils.tr(
                                                'copy_trading_disabled',
                                              ),
                                      onChanged:
                                          enabled
                                              ? (s) {
                                                final n = num.tryParse(
                                                  s.trim(),
                                                );
                                                if (n == null) return;
                                                if (controller.slTpMode.value ==
                                                    'pip') {
                                                  controller
                                                      .takeProfitPips
                                                      .value = n.toDouble();
                                                } else {
                                                  controller
                                                      .takeProfitDollar
                                                      .value = n.toDouble();
                                                }
                                              }
                                              : null,
                                      inputFormatters: [
                                        FilteringTextInputFormatter.allow(
                                          RegExp(r'[0-9.]'),
                                        ),
                                        // const SingleDecimalTextFormatter(),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                              SizedBox(width: 10.w),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      controller.slTpMode.value == 'pip'
                                          ? TranslationUtils.tr(
                                            'copy_trading_stop_loss_pips',
                                          )
                                          : TranslationUtils.tr(
                                            'copy_trading_stop_loss_dollar',
                                          ),
                                      style: AppTextStyles.caption,
                                    ),
                                    SizedBox(height: 6.h),
                                    LabeledAppTextField(
                                      label: '',
                                      controller: slCtrl,
                                      keyboardType:
                                          const TextInputType.numberWithOptions(
                                            decimal: true,
                                          ),
                                      hintText:
                                          enabled
                                              ? (controller.slTpMode.value ==
                                                      'pip'
                                                  ? TranslationUtils.tr(
                                                    'copy_trading_eg_5_50',
                                                  )
                                                  : TranslationUtils.tr(
                                                    'copy_trading_eg_20_00',
                                                  ))
                                              : TranslationUtils.tr(
                                                'copy_trading_disabled',
                                              ),
                                      onChanged:
                                          enabled
                                              ? (s) {
                                                final n = num.tryParse(
                                                  s.trim(),
                                                );
                                                if (n == null) return;
                                                if (controller.slTpMode.value ==
                                                    'pip') {
                                                  controller
                                                      .stopLossPips
                                                      .value = n.toDouble();
                                                } else {
                                                  controller
                                                      .stopLossDollar
                                                      .value = n.toDouble();
                                                }
                                              }
                                              : null,
                                      inputFormatters: [
                                        FilteringTextInputFormatter.allow(
                                          RegExp(r'[0-9.]'),
                                        ),
                                        const SingleDecimalTextFormatter(),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),

                          SizedBox(height: 10.h),
                          Text(
                            TranslationUtils.tr(
                              'subscribe_to_plan_screen_your_own_tp_sl_will_be',
                            ),
                            style: AppTextStyles.caption,
                          ),
                        ],
                      ],
                    );
                  }),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SmallChoiceChip extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;
  const _SmallChoiceChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10.r),
      child: Container(
        padding: EdgeInsets.symmetric(horizontal: 12.w, vertical: 8.h),
        decoration: BoxDecoration(
          color: selected ? AppColors.primary : AppColors.card,
          borderRadius: BorderRadius.circular(10.r),
          border: Border.all(
            color:
                selected
                    ? AppColors.primary
                    : AppColors.border.withValues(alpha: 0.18),
          ),
        ),
        child: Text(
          label,
          style: AppTextStyles.bodyText.copyWith(
            fontSize: 12.sp,
            fontWeight: FontWeight.w600,
            color:
                selected
                    ? AppColors.onColoredBackground
                    : AppColors.textPrimary,
          ),
        ),
      ),
    );
  }
}

class _MiniPresetChip extends StatelessWidget {
  final String label;
  final VoidCallback onTap;
  final bool selected;
  const _MiniPresetChip({
    required this.label,
    required this.onTap,
    required this.selected,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8.r),
      child: Container(
        padding: EdgeInsets.symmetric(horizontal: 10.w, vertical: 6.h),
        decoration: BoxDecoration(
          color: selected ? AppColors.primary : AppColors.chipSurface,
          borderRadius: BorderRadius.circular(8.r),
          border: Border.all(
            color:
                selected
                    ? AppColors.primary
                    : AppColors.border.withValues(alpha: 0.18),
          ),
        ),
        child: Text(
          label,
          style: AppTextStyles.bodyText.copyWith(
            fontSize: 11.sp,
            fontWeight: FontWeight.w700,
            color:
                selected ? AppColors.onColoredBackground : AppColors.textGrey,
          ),
        ),
      ),
    );
  }
}

class _ModeChip extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback? onTap;
  const _ModeChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12.r),
      child: Container(
        padding: EdgeInsets.symmetric(horizontal: 12.w, vertical: 8.h),
        decoration: BoxDecoration(
          color: selected ? AppColors.primary : AppColors.chipSurface,
          borderRadius: BorderRadius.circular(12.r),
          border: Border.all(
            color:
                selected
                    ? AppColors.primary
                    : AppColors.border.withValues(alpha: 0.18),
          ),
        ),
        child: Text(
          label,
          style: AppTextStyles.bodyText.copyWith(
            fontSize: 12.sp,
            fontWeight: FontWeight.w800,
            color:
                selected
                    ? AppColors.onColoredBackground
                    : AppColors.textPrimary,
          ),
        ),
      ),
    );
  }
}

class _SelectItem {
  final String value;
  final String label;
  const _SelectItem({required this.value, required this.label});
}

class _SelectTile extends StatelessWidget {
  final String value;
  final List<_SelectItem> items;
  final ValueChanged<String> onChanged;
  const _SelectTile({
    required this.value,
    required this.items,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.symmetric(horizontal: 12.w, vertical: 2.h),
      decoration: BoxDecoration(
        color: AppColors.card,
        borderRadius: BorderRadius.circular(12.r),
        border: Border.all(color: AppColors.border.withValues(alpha: 0.15)),
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<String>(
          value: value,
          isExpanded: true,
          items:
              items
                  .map(
                    (e) => DropdownMenuItem<String>(
                      value: e.value,
                      child: Text(
                        e.label,
                        style: AppTextStyles.bodyText.copyWith(
                          fontSize: 13.sp,
                          fontWeight: FontWeight.w600,
                          color: AppColors.textPrimary,
                        ),
                      ),
                    ),
                  )
                  .toList(),
          onChanged: (v) {
            if (v != null) onChanged(v);
          },
        ),
      ),
    );
  }
}

class _InvestmentCard extends StatelessWidget {
  final TextEditingController investmentCtrl;
  final num minCapital;
  final String currency;
  final ValueChanged<String> onQuickFill;
  const _InvestmentCard({
    required this.investmentCtrl,
    required this.minCapital,
    required this.currency,
    required this.onQuickFill,
  });

  @override
  Widget build(BuildContext context) {
    return _Card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          LabeledAppTextField(
            label: TranslationUtils.trArgs(
              'copy_trading_investment_amount_in',
              {'currency': currency.toUpperCase()},
            ),
            controller: investmentCtrl,
            // The whole account equity is copied, so the amount is not editable.
            readOnly: true,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            hintText:
                minCapital > 0
                    ? TranslationUtils.trArgs('copy_trading_eg_100_05_min', {
                      'min': '$minCapital',
                    })
                    : TranslationUtils.tr('copy_trading_eg_100_05'),
            inputFormatters: [
              FilteringTextInputFormatter.allow(RegExp(r'[0-9.]')),
              const SingleDecimalTextFormatter(),
            ],
            prefixIcon: Padding(
              padding: EdgeInsets.all(0.w),
              child: Text(
                CopyTradingFormat.symbol(currency),
                style: AppTextStyles.input,
              ),
            ),
          ),
          SizedBox(height: 6.h),
          if (minCapital > 0)
            Text(
              TranslationUtils.trArgs('copy_trading_minimum_investment_colon', {
                'amount': '${CopyTradingFormat.symbol(currency)}$minCapital',
              }),
              style: AppTextStyles.caption,
            ),
        ],
      ),
    );
  }
}

class _Card extends StatelessWidget {
  final Widget child;
  const _Card({required this.child});

  @override
  Widget build(BuildContext context) {
    const clamped = 0.03;
    return Container(
      padding: EdgeInsets.all(14.r),
      decoration: BoxDecoration(
        color: AppColors.card,
        borderRadius: BorderRadius.circular(14.r),
        border: Border.all(color: AppColors.border.withValues(alpha: 0.15)),
        boxShadow: [
          BoxShadow(
            color: AppColors.textPrimary.withValues(alpha: clamped),
            blurRadius: 16,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: child,
    );
  }
}

class _ErrorState extends StatelessWidget {
  final String message;
  final VoidCallback onRetry;
  const _ErrorState({required this.message, required this.onRetry});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: EdgeInsets.all(16.r),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.error_outline, size: 40.r, color: AppColors.error),
            SizedBox(height: 10.h),
            Text(
              message,
              textAlign: TextAlign.center,
              style: AppTextStyles.bodyText.copyWith(color: AppColors.textGrey),
            ),
            SizedBox(height: 12.h),
            ElevatedButton(
              onPressed: onRetry,
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.brandPrimary,
                padding: EdgeInsets.zero,
              ),
              child: SizedBox(
                height: 44.h,
                child: Center(
                  child: Text(
                    TranslationUtils.tr('common_retry'),
                    style: AppTextStyles.button,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _PlanInfoCard extends StatelessWidget {
  final CopyTradingPlan plan;
  const _PlanInfoCard({required this.plan});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: EdgeInsets.all(14.r),
      decoration: BoxDecoration(
        color: AppColors.card,
        borderRadius: BorderRadius.circular(14.r),
        border: Border.all(color: AppColors.border.withValues(alpha: 0.15)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(
                plan.planName,
                style: AppTextStyles.cardTitle.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
              const Spacer(),
              if (plan.commissionType.isNotEmpty)
                _Pill(
                  text: plan.commissionType.toUpperCase(),
                  tone: _PillTone.primary,
                ),
            ],
          ),
          SizedBox(height: 8.h),
          Wrap(
            spacing: 12.w,
            runSpacing: 4.h,
            children: [
              Text(
                TranslationUtils.trArgs('copy_trading_min_value', {
                  'value': '\$${plan.minimumCapital}',
                }),
                style: AppTextStyles.caption,
              ),
              Text(
                TranslationUtils.trArgs('copy_trading_fee_value', {
                  'value':
                      plan.commissionLabel.isNotEmpty
                          ? plan.commissionLabel
                          : plan.commissionType,
                }),
                style: AppTextStyles.caption,
              ),
              if (plan.subscriptionFee > 0)
                Text(
                  TranslationUtils.trArgs('copy_trading_amount_per_days', {
                    'amount': CopyTradingFormat.money(plan.subscriptionFee),
                    'days': '${plan.subscriptionPeriodDays}',
                  }),
                  style: AppTextStyles.caption,
                ),
            ],
          ),
          SizedBox(height: 6.h),
          Text(
            TranslationUtils.trArgs('copy_trading_grace_days', {
              'days': '${plan.noFeeDays}',
            }),
            style: AppTextStyles.caption,
          ),
        ],
      ),
    );
  }
}

class _PlanDropdown extends StatelessWidget {
  final List<CopyTradingPlan> plans;
  final CopyTradingPlan? selected;
  final ValueChanged<CopyTradingPlan> onChanged;
  const _PlanDropdown({
    required this.plans,
    required this.selected,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.symmetric(horizontal: 12.w, vertical: 2.h),
      decoration: BoxDecoration(
        color: AppColors.card,
        borderRadius: BorderRadius.circular(12.r),
        border: Border.all(color: AppColors.border.withValues(alpha: 0.15)),
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<int?>(
          value: selected?.planId,
          isExpanded: true,
          items:
              plans
                  .map(
                    (p) => DropdownMenuItem<int>(
                      value: p.planId,
                      child: Text(
                        TranslationUtils.trArgs(
                          'copy_trading_plan_option_summary',
                          {
                            'plan':
                                p.planName.isNotEmpty
                                    ? p.planName
                                    : TranslationUtils.trArgs(
                                      'copy_trading_plan_numbered',
                                      {'id': '${p.planId}'},
                                    ),
                            'fee':
                                p.subscriptionFee > 0
                                    ? '\$${p.subscriptionFee}'
                                    : p.commissionLabel,
                            'days': '${p.subscriptionPeriodDays}',
                          },
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppTextStyles.black14500,
                      ),
                    ),
                  )
                  .toList(),
          onChanged: (v) {
            if (v == null) return;
            for (final p in plans) {
              if (p.planId == v) {
                onChanged(p);
                break;
              }
            }
          },
        ),
      ),
    );
  }
}

class _AccountListPicker extends StatelessWidget {
  final List<EligibleCopyAccount> accounts;
  final EligibleCopyAccount? selected;
  final num minCapital;
  final ValueChanged<EligibleCopyAccount> onChanged;
  const _AccountListPicker({
    required this.accounts,
    required this.selected,
    required this.minCapital,
    required this.onChanged,
  });

  bool _isBelowMin(EligibleCopyAccount a) =>
      minCapital > 0 && a.equity < minCapital;

  bool _isBlocked(EligibleCopyAccount a) => !a.isEligible || _isBelowMin(a);

  @override
  Widget build(BuildContext context) {
    final eligibleCount = accounts.where((a) => !_isBlocked(a)).length;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: double.infinity,
          decoration: BoxDecoration(
            color: AppColors.card,
            borderRadius: BorderRadius.circular(12.r),
            border: Border.all(color: AppColors.border.withValues(alpha: 0.15)),
          ),
          child: ListView.separated(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            padding: EdgeInsets.zero,
            itemCount: accounts.length,
            separatorBuilder:
                (_, __) => Divider(
                  height: 1,
                  color: AppColors.border.withValues(alpha: 0.12),
                ),
            itemBuilder: (context, index) {
              final a = accounts[index];
              final belowMin = _isBelowMin(a);
              final blocked = _isBlocked(a);
              final isSelected = selected?.id == a.id;
              final alreadyCopying = a.isEnrolled || a.subscriptions.isNotEmpty;

              return InkWell(
                onTap: blocked ? null : () => onChanged(a),
                child: Container(
                  padding: EdgeInsetsDirectional.fromSTEB(
                    12.w,
                    12.h,
                    12.w,
                    12.h,
                  ),
                  decoration: BoxDecoration(
                    color:
                        isSelected
                            ? AppColors.primary.withOpacity(0.06)
                            : Colors.transparent,
                    borderRadius: BorderRadius.only(
                      topLeft: Radius.circular(index == 0 ? 12.r : 0),
                      topRight: Radius.circular(index == 0 ? 12.r : 0),
                      bottomLeft: Radius.circular(
                        index == accounts.length - 1 ? 12.r : 0,
                      ),
                      bottomRight: Radius.circular(
                        index == accounts.length - 1 ? 12.r : 0,
                      ),
                    ),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              a.metaAccountNumber,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: AppTextStyles.black14600.copyWith(
                                color:
                                    blocked
                                        ? AppColors.textGrey
                                        : AppColors.textPrimary,
                              ),
                            ),
                            SizedBox(height: 3.h),
                            Text(
                              TranslationUtils.trArgs(
                                'copy_trading_account_row_summary',
                                {
                                  'balance': CopyTradingFormat.money(
                                    a.balance,
                                    currency: a.currency,
                                  ),
                                  'type':
                                      a.accountType.isNotEmpty
                                          ? a.accountType.toUpperCase()
                                          : TranslationUtils.tr(
                                            'transaction_history_account_label',
                                          ),
                                  'equity': CopyTradingFormat.money(
                                    a.equity,
                                    currency: a.currency,
                                  ),
                                },
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: AppTextStyles.caption.copyWith(
                                color:
                                    blocked
                                        ? AppColors.textGrey
                                        : AppTextStyles.caption.color,
                              ),
                            ),
                            if (!a.isEligible &&
                                a.ineligibilityLabel.isNotEmpty) ...[
                              SizedBox(height: 3.h),
                              Text(
                                a.ineligibilityLabel,
                                style: AppTextStyles.caption.copyWith(
                                  color: AppColors.warning,
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                      SizedBox(width: 10.w),
                      if (!a.isEligible)
                        _Pill(
                          text: TranslationUtils.tr('copy_trading_cannot_copy'),
                          tone: _PillTone.warning,
                        )
                      else if (belowMin)
                        _Pill(
                          text: TranslationUtils.tr('copy_trading_below_min'),
                          tone: _PillTone.warning,
                        )
                      else if (alreadyCopying)
                        _Pill(
                          text: TranslationUtils.tr(
                            'copy_trading_already_copying',
                          ),
                          tone: _PillTone.success,
                          icon: Icons.check_circle,
                        )
                      else if (isSelected)
                        _Pill(
                          text: TranslationUtils.tr('copy_trading_selected'),
                          tone: _PillTone.primary,
                          icon: Icons.check,
                        ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
        if (accounts.isNotEmpty && eligibleCount == 0)
          Padding(
            padding: EdgeInsets.only(top: 8.h),
            child: Text(
              TranslationUtils.tr(
                'subscribe_to_plan_screen_no_eligible_accounts_found_2',
              ),
              style: AppTextStyles.cardSubtitle,
            ),
          ),
      ],
    );
  }
}

class _BottomBar extends StatelessWidget {
  final bool isLoading;
  final RxInt step;
  final bool isEditMode;
  final VoidCallback onNext;
  final Future<void> Function() onSubscribe;

  /// Disables Subscribe / Save on the last step (terms not ticked, KYC
  /// missing, safety settings still loading).
  final bool submitBlocked;
  const _BottomBar({
    required this.isLoading,
    required this.step,
    required this.isEditMode,
    required this.onNext,
    required this.onSubscribe,
    this.submitBlocked = false,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.fromLTRB(16.w, 12.h, 16.w, 16.h),
      decoration: BoxDecoration(
        color: AppColors.tradeBackgroundCenterColor,
        border: Border(
          top: BorderSide(color: AppColors.border.withValues(alpha: 0.15)),
        ),
      ),
      child: Obx(() {
        final s = step.value;
        final loading = isLoading;
        return SafeArea(
          child: Row(
            children: [
              Expanded(
                child: SizedBox(
                  height: 44.h,
                  child: OutlinedButton(
                    onPressed:
                        loading
                            ? null
                            : () {
                              if (isEditMode) {
                                Get.back();
                                return;
                              }
                              if (s == 0) {
                                Get.back();
                              } else {
                                step.value = 0;
                              }
                            },
                    style: OutlinedButton.styleFrom(
                      padding: EdgeInsets.zero,
                      side: BorderSide(
                        color: AppColors.primary.withOpacity(0.55),
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10.r),
                      ),
                    ),
                    child: Text(
                      TranslationUtils.tr('navigation_back'),
                      style: AppTextStyles.outlinedButton,
                    ),
                  ),
                ),
              ),
              SizedBox(width: 12.w),
              Expanded(
                child: SizedBox(
                  height: 44.h,
                  child: ElevatedButton(
                    onPressed:
                        loading || (s == 1 && submitBlocked)
                            ? null
                            : () async {
                              if (s == 0) {
                                onNext();
                              } else {
                                await onSubscribe();
                              }
                            },
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.brandPrimary,
                      padding: EdgeInsets.zero,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10.r),
                      ),
                    ),
                    child:
                        loading
                            ? SizedBox(
                              width: 18.r,
                              height: 18.r,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: AppColors.onColoredBackground,
                              ),
                            )
                            : Text(
                              isEditMode
                                  ? TranslationUtils.tr('general_save')
                                  : (s == 0
                                      ? TranslationUtils.tr('navigation_next')
                                      : TranslationUtils.tr(
                                        'copy_trading_subscribe',
                                      )),
                              style: AppTextStyles.button,
                            ),
                  ),
                ),
              ),
            ],
          ),
        );
      }),
    );
  }
}

enum _PillTone { primary, warning, success }

class _Pill extends StatelessWidget {
  final String text;
  final _PillTone tone;
  final IconData? icon;
  const _Pill({required this.text, required this.tone, this.icon});

  @override
  Widget build(BuildContext context) {
    final Color bg;
    final Color border;
    final Color fg;
    if (tone == _PillTone.primary) {
      bg = AppColors.primary.withOpacity(0.10);
      border = AppColors.primary.withOpacity(0.22);
      fg = AppColors.primary;
    } else if (tone == _PillTone.success) {
      bg = AppColors.green.withOpacity(0.12);
      border = AppColors.green.withOpacity(0.25);
      fg = AppColors.green;
    } else {
      bg = AppColors.warning.withOpacity(0.12);
      border = AppColors.warning.withOpacity(0.25);
      fg = AppColors.warning;
    }
    return Container(
      padding: EdgeInsets.symmetric(horizontal: 10.w, vertical: 4.h),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: border),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 14.r, color: fg),
            SizedBox(width: 5.w),
          ],
          Text(
            text,
            style: AppTextStyles.bodyText.copyWith(
              fontSize: 11.sp,
              fontWeight: FontWeight.w600,
              color: fg,
            ),
          ),
        ],
      ),
    );
  }
}

class _InlineError extends StatelessWidget {
  final String message;
  final VoidCallback onRetry;
  const _InlineError({required this.message, required this.onRetry});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: EdgeInsets.all(12.r),
      decoration: BoxDecoration(
        color: AppColors.error.withOpacity(0.06),
        borderRadius: BorderRadius.circular(12.r),
        border: Border.all(color: AppColors.error.withOpacity(0.18)),
      ),
      child: Row(
        children: [
          Icon(Icons.error_outline, size: 18.r, color: AppColors.error),
          SizedBox(width: 8.w),
          Expanded(
            child: Text(
              message,
              style: AppTextStyles.caption.copyWith(color: AppColors.error),
            ),
          ),
          SizedBox(width: 8.w),
          TextButton(
            onPressed: onRetry,
            style: TextButton.styleFrom(padding: EdgeInsets.zero),
            child: Text(
              TranslationUtils.tr('common_retry'),
              style: AppTextStyles.textButton,
            ),
          ),
        ],
      ),
    );
  }
}
