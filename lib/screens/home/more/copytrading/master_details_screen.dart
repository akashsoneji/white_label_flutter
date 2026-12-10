import 'package:crm_app/constants/color.dart';
import 'package:crm_app/widgets/app_svg_back_button.dart';
import 'package:crm_app/widgets/common_loading_widget.dart';
import 'package:crm_app/constants/text_styles.dart';
import 'package:crm_app/controllers/copy_trading/copy_trading_master_details_controller.dart';
import 'package:crm_app/controllers/copy_trading/copy_trading_hub_controller.dart';
import 'package:crm_app/controllers/copy_trading/copy_trading_private_profile_controller.dart';
import 'package:crm_app/screens/home/more/copytrading/widgets/invite_code_redeem_box.dart';
import 'package:crm_app/screens/home/more/copytrading/widgets/private_master_badge.dart';
import 'package:crm_app/services/language_service.dart';
import 'package:crm_app/utils/copy_trading_format.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:get/get.dart';

import 'subscribe_to_plan_screen.dart';

class MasterDetailsScreen extends StatelessWidget {
  final String masterCode;
  final String? masterNickname;

  /// Plan tapped on Explore; opens the profile scoped to it (`plan_id`).
  final int? planId;
  const MasterDetailsScreen({
    super.key,
    required this.masterCode,
    this.masterNickname,
    this.planId,
  });

  @override
  Widget build(BuildContext context) {
    final controller = Get.put(
      CopyTradingMasterDetailsController(
        masterCode: masterCode,
        initialPlanId: (planId ?? 0) > 0 ? planId.toString() : '',
      ),
    );

    return Scaffold(
      backgroundColor: AppColors.tradeBackgroundCenterColor,
      appBar: AppBar(
        scrolledUnderElevation: 0,
        backgroundColor: AppColors.tradeBackgroundCenterColor,
        elevation: 0,
        centerTitle: true,
        title: Text(
          masterNickname?.isNotEmpty == true
              ? masterNickname!
              : TranslationUtils.tr('copy_trading_master'),
          style: AppTextStyles.heading.copyWith(
            color: AppColors.textPrimary,
            fontWeight: FontWeight.w600,
          ),
        ),
        leading: AppSvgBackButton(
          onPressed: () => AppSvgBackButton.popRoute(context),
          iconWidth: 30.w,
          iconHeight: 30.h,
        ),

        actions: [
          IconButton(
            onPressed: () => controller.loadProfile(showLoading: true),
            icon: Icon(Icons.refresh, size: 20.r, color: AppColors.textPrimary),
          ),
        ],
      ),
      body: Obx(() {
        if (controller.isLoading.value) {
          return Center(child: CircularProgressIndicator());
        }
        if (controller.errorMessage.value.isNotEmpty) {
          final unavailable = controller.isMasterUnavailable.value;
          final errorState = _ErrorState(
            message: controller.errorMessage.value,
            isUnavailable: unavailable,
            onRetry:
                () =>
                    unavailable
                        ? Get.back()
                        : controller.loadProfile(showLoading: true),
          );
          if (!unavailable) return errorState;
          // 404 also means "private and you have no access" (TSK-0207).
          return Column(
            children: [
              Expanded(child: errorState),
              _PrivateMasterInviteBox(
                onRedeemed: (result) {
                  if (result.masterCode == masterCode) {
                    controller.loadProfile(showLoading: true);
                  } else {
                    Get.off(
                      () => MasterDetailsScreen(masterCode: result.masterCode),
                    );
                  }
                },
              ),
            ],
          );
        }

        final profile = controller.profile.value;
        if (profile == null) {
          return Center(
            child: Text(TranslationUtils.tr('master_details_screen_no_data')),
          );
        }

        return RefreshIndicator(
          onRefresh: () => controller.loadProfile(showLoading: false),
          child: DefaultTabController(
            length: 2,
            child: ListView(
              // Edge-to-edge Android draws the system nav bar over the body.
              padding: EdgeInsetsDirectional.fromSTEB(
                16.w,
                10.h,
                16.w,
                22.h + MediaQuery.paddingOf(context).bottom,
              ),
              children: [
                _MasterHeroCard(profile: profile, masterCode: masterCode),
                SizedBox(height: 12.h),
                _KpiGrid(profile: profile),
                SizedBox(height: 12.h),
                _PerformanceCard(
                  profile: profile,
                  controller: controller,
                  masterCode: masterCode,
                ),
                SizedBox(height: 12.h),
                _AvailablePlansCard(profile: profile, masterCode: masterCode),
                SizedBox(height: 12.h),
                _OrdersCard(profile: profile, controller: controller),
              ],
            ),
          ),
        );
      }),
    );
  }
}

/// Shows the invite code box under "master not found" only while the
/// broker has private profiles switched on.
class _PrivateMasterInviteBox extends StatefulWidget {
  const _PrivateMasterInviteBox({required this.onRedeemed});

  final ValueChanged<CopyTradingInviteRedeemResult> onRedeemed;

  @override
  State<_PrivateMasterInviteBox> createState() =>
      _PrivateMasterInviteBoxState();
}

class _PrivateMasterInviteBoxState extends State<_PrivateMasterInviteBox> {
  bool _enabled = false;

  @override
  void initState() {
    super.initState();
    CopyTradingInviteApi.fetchStatus().then((status) {
      if (mounted) setState(() => _enabled = status.enabled);
    });
  }

  @override
  Widget build(BuildContext context) {
    if (!_enabled) return const SizedBox.shrink();
    return SafeArea(
      top: false,
      child: Padding(
        padding: EdgeInsetsDirectional.fromSTEB(16.w, 0, 16.w, 16.h),
        child: InviteCodeRedeemBox(onRedeemed: widget.onRedeemed),
      ),
    );
  }
}

class _MasterHeroCard extends StatelessWidget {
  final CopyTradingMasterProfile profile;
  final String masterCode;
  const _MasterHeroCard({required this.profile, required this.masterCode});

  @override
  Widget build(BuildContext context) {
    final sinceDays = profile.withUsDays ?? _daysSince(profile.memberSince);
    final masterLabel =
        profile.nickname.isNotEmpty ? profile.nickname : profile.name;
    // Plan-scoped profile (web: plan name as title, "by <master>" below).
    final selectedPlan =
        profile.profileScope == 'plan'
            ? profile.plans
                .where((p) => p.planId.toString() == profile.selectedPlanId)
                .firstOrNull
            : null;

    return Container(
      padding: EdgeInsets.all(14.r),
      decoration: BoxDecoration(
        color: AppColors.card,
        borderRadius: BorderRadius.circular(14.r),
        border: Border.all(color: AppColors.border),
        boxShadow: [
          BoxShadow(
            color: AppColors.border.withValues(alpha: 0.03),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 48.r,
                height: 48.r,
                decoration: BoxDecoration(
                  color: AppColors.primary.withOpacity(0.10),
                  borderRadius: BorderRadius.circular(14.r),
                ),
                alignment: Alignment.center,
                child: Text(
                  (profile.nickname.isNotEmpty
                          ? profile.nickname
                          : profile.name)
                      .trim()
                      .toUpperCase()
                      .padRight(1)
                      .substring(0, 1),
                  style: AppTextStyles.bodyText.copyWith(
                    fontSize: 18.sp,
                    fontWeight: FontWeight.w600,
                    color: AppColors.primary,
                  ),
                ),
              ),
              SizedBox(width: 12.w),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            selectedPlan != null
                                ? selectedPlan.planName
                                : masterLabel,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppTextStyles.bodyText.copyWith(
                              fontSize: 16.sp,
                              fontWeight: FontWeight.w600,
                              color: AppColors.textPrimary,
                            ),
                          ),
                        ),
                        if (profile.isPrivate) ...[
                          SizedBox(width: 6.w),
                          const PrivateMasterBadge(),
                        ],
                      ],
                    ),
                    if (selectedPlan != null) ...[
                      SizedBox(height: 2.h),
                      Text(
                        '${TranslationUtils.tr('copy_trading_by_master')} $masterLabel',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppTextStyles.bodyText.copyWith(
                          fontSize: 12.sp,
                          color: AppColors.textGrey,
                        ),
                      ),
                    ],
                    SizedBox(height: 8.h),
                    // Same tags as web: RISK · code · Active N days.
                    Wrap(
                      spacing: 6.w,
                      runSpacing: 6.h,
                      children: [
                        if (profile.riskScore != null)
                          _HeroTag(
                            label:
                                TranslationUtils.trArgs(
                                  'copy_trading_risk_value',
                                  {'score': '${profile.riskScore}'},
                                ).toUpperCase(),
                            color: _riskColor(profile.riskScore!),
                          ),
                        _HeroTag(
                          label:
                              profile.masterCode.isNotEmpty
                                  ? profile.masterCode
                                  : masterCode,
                        ),
                        if (sinceDays != null)
                          _HeroTag(
                            label: TranslationUtils.trArgs(
                              'copy_trading_active_days_value',
                              {'days': '$sinceDays'},
                            ),
                            color: AppColors.green,
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
          SizedBox(height: 14.h),
          _SubscribeCta(profile: profile, masterCode: masterCode),
          SizedBox(height: 12.h),
          Container(
            width: double.infinity,
            padding: EdgeInsets.all(14.r),
            decoration: BoxDecoration(
              color: AppColors.tradeBackgroundCenterColor.withOpacity(0.35),
              borderRadius: BorderRadius.circular(14.r),
              border: Border.all(color: AppColors.border),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  TranslationUtils.tr(
                    'master_plan_detail_screen_strategy_description',
                  ),
                  style: AppTextStyles.bodyText.copyWith(
                    fontSize: 12.sp,
                    fontWeight: FontWeight.w500,
                    color: AppColors.textPrimary,
                  ),
                ),
                SizedBox(height: 8.h),
                Text(
                  profile.strategyDescription.trim().isEmpty
                      ? TranslationUtils.tr(
                        'copy_trading_no_strategy_description_provided',
                      )
                      : profile.strategyDescription,
                  style: AppTextStyles.bodyText.copyWith(
                    fontSize: 12.sp,
                    color: AppColors.textGrey,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

int? _daysSince(String isoOrDate) {
  final dt = DateTime.tryParse(isoOrDate);
  if (dt == null) return null;
  final now = DateTime.now();
  final diff = now.difference(DateTime(dt.year, dt.month, dt.day)).inDays;
  return diff < 0 ? 0 : diff;
}

Color _riskColor(int score) {
  if (score <= 3) return AppColors.green;
  if (score <= 6) return AppColors.warning;
  return AppColors.error;
}

/// `$10` for whole amounts, `$10.50` otherwise.
String _money(num value) =>
    value == value.roundToDouble()
        ? '\$${value.toInt()}'
        : '\$${value.toStringAsFixed(2)}';

String _signedMoney(num value) =>
    '${value >= 0 ? '+' : '-'}\$${value.abs().toStringAsFixed(2)}';

String _copiersText(CopyTradingPlan plan) =>
    '${plan.activeCopiersCount} / ${plan.maxCopiers > 0 ? plan.maxCopiers : '∞'}';

/// Plan the hero CTA subscribes to: the plan in view, else the first open one.
CopyTradingPlan? _ctaPlan(CopyTradingMasterProfile profile) {
  if (profile.plans.isEmpty) return null;
  final selected =
      profile.plans
          .where((p) => p.planId.toString() == profile.selectedPlanId)
          .firstOrNull;
  if (selected != null) return selected;
  return profile.plans.where((p) => !p.isFull && !p.isEnrolled).firstOrNull ??
      profile.plans.first;
}

/// Why a plan can't be subscribed to, or null when it can.
String? _blockedReason(CopyTradingPlan? plan) {
  if (plan == null) return TranslationUtils.tr('copy_trading_no_plans_yet');
  if (plan.isEnrolled) return TranslationUtils.tr('copy_trading_subscribed');
  if (plan.isFull) return TranslationUtils.tr('copy_trading_plan_full');
  return null;
}

Future<void> _openSubscribe(String masterCode, CopyTradingPlan plan) async {
  if (!Get.isRegistered<CopyTradingHubController>()) {
    Get.put(CopyTradingHubController());
  }
  await Get.to(() => SubscribeToPlanScreen(masterCode: masterCode, plan: plan));
  // Picks up the new "Subscribed" state and copier count.
  if (Get.isRegistered<CopyTradingMasterDetailsController>()) {
    Get.find<CopyTradingMasterDetailsController>().loadProfile(
      showLoading: false,
    );
  }
}

class _HeroTag extends StatelessWidget {
  final String label;
  final Color? color;
  const _HeroTag({required this.label, this.color});

  @override
  Widget build(BuildContext context) {
    final tint = color ?? AppColors.textGrey;
    return Container(
      padding: EdgeInsets.symmetric(horizontal: 8.w, vertical: 3.h),
      decoration: BoxDecoration(
        color: tint.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(6.r),
        border: Border.all(color: tint.withValues(alpha: 0.30)),
      ),
      child: Text(
        label,
        style: AppTextStyles.bodyText.copyWith(
          fontSize: 10.sp,
          fontWeight: FontWeight.w700,
          color: tint,
        ),
      ),
    );
  }
}

class _SubscribeCta extends StatelessWidget {
  final CopyTradingMasterProfile profile;
  final String masterCode;
  const _SubscribeCta({required this.profile, required this.masterCode});

  @override
  Widget build(BuildContext context) {
    final plan = _ctaPlan(profile);
    final blocked = _blockedReason(plan);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(
          height: 44.h,
          child: ElevatedButton.icon(
            onPressed:
                blocked != null || plan == null
                    ? null
                    : () => _openSubscribe(masterCode, plan),
            icon: Icon(
              blocked == null
                  ? Icons.add_circle_outline
                  : (plan?.isEnrolled == true
                      ? Icons.check_circle_outline
                      : Icons.block),
              size: 18.r,
            ),
            label: Text(
              blocked ?? TranslationUtils.tr('copy_trading_subscribe_to_plan'),
              style: AppTextStyles.bodyText.copyWith(
                fontSize: 14.sp,
                fontWeight: FontWeight.w600,
                color:
                    blocked == null
                        ? AppColors.onColoredBackground
                        : AppColors.textGrey,
              ),
            ),
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.brandPrimary,
              foregroundColor: AppColors.onColoredBackground,
              disabledBackgroundColor: AppColors.border.withValues(alpha: 0.5),
              disabledForegroundColor: AppColors.textGrey,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12.r),
              ),
              elevation: 0,
            ),
          ),
        ),
        if (plan != null && plan.minimumCapital > 0) ...[
          SizedBox(height: 6.h),
          Text(
            TranslationUtils.trArgs('copy_trading_minimum_investment_value', {
              'amount': _money(plan.minimumCapital),
            }),
            textAlign: TextAlign.center,
            style: AppTextStyles.bodyText.copyWith(
              fontSize: 11.sp,
              color: AppColors.textGrey,
              fontWeight: FontWeight.w500,
            ),
          ),
        ],
      ],
    );
  }
}

/// The 6 headline numbers from the web profile, 2 per row (3 on wide screens).
class _KpiGrid extends StatelessWidget {
  final CopyTradingMasterProfile profile;
  const _KpiGrid({required this.profile});

  @override
  Widget build(BuildContext context) {
    final plan = _ctaPlan(profile);
    final minInvestment =
        profile.plans.isEmpty
            ? null
            : (profile.selectedPlanId.isNotEmpty && plan != null
                ? plan.minimumCapital
                : profile.plans
                    .map((p) => p.minimumCapital)
                    .reduce((a, b) => a < b ? a : b));
    final drawdown = profile.maxDrawdown.abs();

    final items = [
      _KpiCard(
        icon: Icons.trending_up_rounded,
        label: TranslationUtils.tr('copy_trading_total_gain'),
        value:
            '${profile.totalGainPercent >= 0 ? '+' : ''}${profile.totalGainPercent.toStringAsFixed(2)}%',
        valueColor:
            profile.totalGainPercent >= 0 ? AppColors.green : AppColors.error,
        caption: TranslationUtils.tr('copy_trading_kpi_all_time'),
        tint: AppColors.green,
      ),
      _KpiCard(
        icon: Icons.account_balance_wallet_outlined,
        label: TranslationUtils.tr('copy_trading_total_pnl'),
        value: _signedMoney(profile.totalPnl),
        valueColor: profile.totalPnl >= 0 ? AppColors.green : AppColors.error,
        caption: TranslationUtils.tr('copy_trading_kpi_realized'),
        tint: AppColors.iconBlue,
      ),
      _KpiCard(
        icon: Icons.trending_down_rounded,
        label: TranslationUtils.tr('copy_trading_max_drawdown'),
        value: '${drawdown > 0 ? '-' : ''}${drawdown.toStringAsFixed(2)}%',
        valueColor: drawdown > 0 ? AppColors.error : AppColors.textPrimary,
        caption: TranslationUtils.tr('copy_trading_kpi_risk_metric'),
        tint: AppColors.error,
      ),
      _KpiCard(
        icon: Icons.people_alt_outlined,
        label: TranslationUtils.tr('copy_trading_active_copiers'),
        value: profile.hideCopiers ? '—' : '${profile.totalCopiers}',
        caption: TranslationUtils.tr('copy_trading_kpi_currently_live'),
        tint: AppColors.iconPurple,
      ),
      _KpiCard(
        icon: Icons.account_balance_outlined,
        label: TranslationUtils.tr('copy_trading_master_equity'),
        value: '\$${profile.masterEquity.toStringAsFixed(2)}',
        caption: TranslationUtils.tr('copy_trading_kpi_current'),
        tint: AppColors.primary,
      ),
      _KpiCard(
        icon: Icons.savings_outlined,
        label: TranslationUtils.tr('copy_trading_min_investment'),
        value: minInvestment == null ? '—' : _money(minInvestment),
        caption: TranslationUtils.tr('copy_trading_kpi_entry_capital'),
        tint: AppColors.iconOrange,
      ),
    ];

    return LayoutBuilder(
      builder: (context, constraints) {
        final columns = constraints.maxWidth >= 600 ? 3 : 2;
        final gap = 10.w;
        final itemWidth =
            (constraints.maxWidth - gap * (columns - 1)) / columns;
        return Wrap(
          spacing: gap,
          runSpacing: gap,
          children: [
            for (final item in items) SizedBox(width: itemWidth, child: item),
          ],
        );
      },
    );
  }
}

class _KpiCard extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;
  final String caption;
  final Color tint;
  final Color? valueColor;
  const _KpiCard({
    required this.icon,
    required this.label,
    required this.value,
    required this.caption,
    required this.tint,
    this.valueColor,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.all(12.r),
      decoration: BoxDecoration(
        color: AppColors.card,
        borderRadius: BorderRadius.circular(14.r),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: EdgeInsets.all(6.r),
                decoration: BoxDecoration(
                  color: tint.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(8.r),
                ),
                child: Icon(icon, size: 16.r, color: tint),
              ),
              SizedBox(width: 8.w),
              Expanded(
                child: Text(
                  label,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: AppTextStyles.bodyText.copyWith(
                    fontSize: 11.sp,
                    fontWeight: FontWeight.w600,
                    color: AppColors.textGrey,
                  ),
                ),
              ),
            ],
          ),
          SizedBox(height: 10.h),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: AlignmentDirectional.centerStart,
            child: Text(
              value,
              style: AppTextStyles.bodyText.copyWith(
                fontSize: 18.sp,
                fontWeight: FontWeight.w700,
                color: valueColor ?? AppColors.textPrimary,
              ),
            ),
          ),
          SizedBox(height: 8.h),
          Container(
            padding: EdgeInsets.symmetric(horizontal: 6.w, vertical: 2.h),
            decoration: BoxDecoration(
              color: AppColors.border.withValues(alpha: 0.4),
              borderRadius: BorderRadius.circular(6.r),
            ),
            child: Text(
              caption,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppTextStyles.bodyText.copyWith(
                fontSize: 9.sp,
                fontWeight: FontWeight.w600,
                color: AppColors.textGrey,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Web "Available plans" table as one tile per plan.
class _AvailablePlansCard extends StatelessWidget {
  final CopyTradingMasterProfile profile;
  final String masterCode;
  const _AvailablePlansCard({required this.profile, required this.masterCode});

  @override
  Widget build(BuildContext context) {
    final plans = profile.plans;
    return Container(
      padding: EdgeInsets.all(14.r),
      decoration: BoxDecoration(
        color: AppColors.card,
        borderRadius: BorderRadius.circular(14.r),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            TranslationUtils.trArgs('copy_trading_available_plans_count', {
              'count': '${plans.length}',
            }),
            style: AppTextStyles.bodyText.copyWith(
              fontSize: 14.sp,
              fontWeight: FontWeight.w600,
              color: AppColors.textPrimary,
            ),
          ),
          SizedBox(height: 10.h),
          if (plans.isEmpty)
            Padding(
              padding: EdgeInsets.symmetric(vertical: 16.h),
              child: Center(
                child: Text(
                  TranslationUtils.tr('copy_trading_no_plans_yet'),
                  textAlign: TextAlign.center,
                  style: AppTextStyles.bodyText.copyWith(
                    fontSize: 12.sp,
                    color: AppColors.textGrey,
                  ),
                ),
              ),
            )
          else
            for (var i = 0; i < plans.length; i++) ...[
              if (i > 0) SizedBox(height: 10.h),
              _PlanTile(
                plan: plans[i],
                server:
                    profile.lpProviderName.isNotEmpty
                        ? profile.lpProviderName
                        : profile.serverType,
                hideCopiers: profile.hideCopiers,
                masterCode: masterCode,
              ),
            ],
        ],
      ),
    );
  }
}

class _PlanTile extends StatelessWidget {
  final CopyTradingPlan plan;
  final String server;
  final bool hideCopiers;
  final String masterCode;
  const _PlanTile({
    required this.plan,
    required this.server,
    required this.hideCopiers,
    required this.masterCode,
  });

  @override
  Widget build(BuildContext context) {
    final blocked = _blockedReason(plan);
    final statusColor =
        plan.isEnrolled
            ? AppColors.primary
            : (plan.isFull ? AppColors.warning : AppColors.green);
    final commission =
        plan.commissionLabel.isNotEmpty
            ? plan.commissionLabel
            : (plan.commissionPercentage > 0
                ? CopyTradingFormat.pct(plan.commissionPercentage)
                : plan.commissionType);

    return Container(
      padding: EdgeInsets.all(12.r),
      decoration: BoxDecoration(
        color: AppColors.tradeBackgroundCenterColor.withValues(alpha: 0.35),
        borderRadius: BorderRadius.circular(12.r),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  plan.planName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTextStyles.bodyText.copyWith(
                    fontSize: 14.sp,
                    fontWeight: FontWeight.w600,
                    color: AppColors.textPrimary,
                  ),
                ),
              ),
              SizedBox(width: 8.w),
              _HeroTag(
                label:
                    blocked ??
                    TranslationUtils.tr('copy_trading_plan_status_open'),
                color: statusColor,
              ),
            ],
          ),
          if (commission.isNotEmpty) ...[
            SizedBox(height: 4.h),
            Row(
              children: [
                Icon(Icons.percent_rounded, size: 13.r, color: AppColors.green),
                SizedBox(width: 4.w),
                Expanded(
                  child: Text(
                    commission,
                    style: AppTextStyles.bodyText.copyWith(
                      fontSize: 12.sp,
                      fontWeight: FontWeight.w500,
                      color: AppColors.textGrey,
                    ),
                  ),
                ),
              ],
            ),
          ],
          SizedBox(height: 10.h),
          Row(
            children: [
              Expanded(
                child: _PlanFact(
                  label: TranslationUtils.tr('my_plans_tab_min_capital'),
                  value: _money(plan.minimumCapital),
                ),
              ),
              Expanded(
                child: _PlanFact(
                  label: TranslationUtils.tr('my_plans_tab_copiers'),
                  value: hideCopiers ? '—' : _copiersText(plan),
                ),
              ),
              Expanded(
                child: _PlanFact(
                  label: TranslationUtils.tr('copy_trading_server'),
                  value: server.isNotEmpty ? server : '—',
                ),
              ),
            ],
          ),
          SizedBox(height: 10.h),
          SizedBox(
            width: double.infinity,
            height: 38.h,
            child: ElevatedButton(
              onPressed:
                  blocked != null
                      ? null
                      : () => _openSubscribe(masterCode, plan),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.brandPrimary,
                foregroundColor: AppColors.onColoredBackground,
                disabledBackgroundColor: AppColors.border.withValues(
                  alpha: 0.5,
                ),
                disabledForegroundColor: AppColors.textGrey,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10.r),
                ),
                elevation: 0,
              ),
              child: Text(
                blocked ?? TranslationUtils.tr('copy_trading_subscribe'),
                style: AppTextStyles.bodyText.copyWith(
                  fontSize: 13.sp,
                  fontWeight: FontWeight.w600,
                  color:
                      blocked == null
                          ? AppColors.onColoredBackground
                          : AppColors.textGrey,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _PlanFact extends StatelessWidget {
  final String label;
  final String value;
  const _PlanFact({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: AppTextStyles.bodyText.copyWith(
            fontSize: 10.sp,
            fontWeight: FontWeight.w600,
            color: AppColors.textGrey,
          ),
        ),
        SizedBox(height: 3.h),
        Text(
          value,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: AppTextStyles.bodyText.copyWith(
            fontSize: 13.sp,
            fontWeight: FontWeight.w600,
            color: AppColors.textPrimary,
          ),
        ),
      ],
    );
  }
}

class _PerformanceCard extends StatelessWidget {
  final CopyTradingMasterProfile profile;
  final CopyTradingMasterDetailsController controller;
  final String masterCode;
  const _PerformanceCard({
    required this.profile,
    required this.controller,
    required this.masterCode,
  });

  @override
  Widget build(BuildContext context) {
    return Obx(() {
      if (controller.isPlanOrTimeframeLoading.value) {
        return Container(
          height: 80.h,
          decoration: BoxDecoration(
            color: AppColors.card,
            borderRadius: BorderRadius.circular(14.r),
            border: Border.all(color: AppColors.border),
          ),
          child: Center(
            child: CommonLoadingWidget(size: 32.0, color: AppColors.primary),
          ),
        );
      }
      return Container(
        padding: EdgeInsets.all(14.r),
        decoration: BoxDecoration(
          color: AppColors.card,
          borderRadius: BorderRadius.circular(14.r),
          border: Border.all(color: AppColors.border),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              TranslationUtils.tr('portfolio_performance'),
              style: AppTextStyles.bodyText.copyWith(
                fontSize: 14.sp,
                fontWeight: FontWeight.w600,
                color: AppColors.textPrimary,
              ),
            ),
            SizedBox(height: 10.h),
            Obx(
              () => Row(
                children: [
                  for (final (i, tf)
                      in const [
                        ('7d', '7D'),
                        ('2w', '2W'),
                        ('1m', '1M'),
                        ('3m', '3M'),
                        ('6m', '6M'),
                        ('all', 'ALL'),
                      ].indexed) ...[
                    if (i > 0) SizedBox(width: 6.w),
                    Expanded(
                      child: _TimeChip(
                        label: tf.$2,
                        selected: controller.selectedTimeframe.value == tf.$1,
                        onTap: () => controller.selectTimeframe(tf.$1),
                      ),
                    ),
                  ],
                ],
              ),
            ),
            SizedBox(height: 12.h),
            if (profile.performanceSeries.isNotEmpty)
              _PerformanceChart(series: profile.performanceSeries)
            else
              Padding(
                padding: EdgeInsets.symmetric(vertical: 24.h),
                child: Center(
                  child: Text(
                    TranslationUtils.tr('master_details_screen_no_data'),
                    style: AppTextStyles.bodyText.copyWith(
                      fontSize: 12.sp,
                      color: AppColors.textGrey,
                    ),
                  ),
                ),
              ),
          ],
        ),
      );
    });
  }
}

class _TimeChip extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback? onTap;
  const _TimeChip({required this.label, required this.selected, this.onTap});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        alignment: Alignment.center,
        padding: EdgeInsets.symmetric(vertical: 7.h),
        decoration: BoxDecoration(
          color:
              selected
                  ? AppColors.primary
                  : AppColors.tradeBackgroundCenterColor.withValues(
                    alpha: 0.35,
                  ),
          borderRadius: BorderRadius.circular(999),
          border: Border.all(
            color: selected ? AppColors.primary : AppColors.border,
          ),
        ),
        child: Text(
          label,
          style: AppTextStyles.bodyText.copyWith(
            fontSize: 11.sp,
            fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
            color:
                selected ? AppColors.onColoredBackground : AppColors.textGrey,
          ),
        ),
      ),
    );
  }
}

class _PerformanceChart extends StatefulWidget {
  final List<PerformanceSeriesPoint> series;

  const _PerformanceChart({required this.series});

  @override
  State<_PerformanceChart> createState() => _PerformanceChartState();
}

class _PerformanceChartState extends State<_PerformanceChart> {
  // Tapping a legend item hides/shows that series, like the web chart.
  bool _showCumulative = true;
  bool _showTrades = true;

  @override
  Widget build(BuildContext context) {
    final series = widget.series;
    if (series.isEmpty) return const SizedBox.shrink();

    final lineSpots = <FlSpot>[];
    final barGroups = <BarChartGroupData>[];
    for (var i = 0; i < series.length; i++) {
      lineSpots.add(
        FlSpot(i.toDouble(), series[i].cumulativeProfit.toDouble()),
      );
      barGroups.add(
        BarChartGroupData(
          x: i,
          barRods: [
            BarChartRodData(
              toY: series[i].profit.toDouble(),
              // Hidden bars stay transparent so the tooltip still works.
              color:
                  !_showTrades
                      ? Colors.transparent
                      : series[i].profit >= 0
                      ? AppColors.green.withValues(alpha: 0.60)
                      : AppColors.error.withValues(alpha: 0.60),
              width: series.length > 30 ? 4 : (series.length > 15 ? 6 : 10),
              // Rounded ends turn tiny trades into dots; keep them square.
              borderRadius: BorderRadius.zero,
            ),
          ],
        ),
      );
    }

    // Cumulative P&L uses the left axis and per-trade P&L the right axis,
    // each with its own scale (as on the web) so small trades stay readable.
    ({double min, double max}) range(Iterable<double> values) {
      var lo = 0.0, hi = 0.0;
      for (final v in values) {
        if (v < lo) lo = v;
        if (v > hi) hi = v;
      }
      if (hi == lo) hi = 1;
      final pad = (hi - lo) * 0.12;
      return (min: lo < 0 ? lo - pad : 0, max: hi + pad);
    }

    final line = range(series.map((e) => e.cumulativeProfit.toDouble()));
    final bars = range(series.map((e) => e.profit.toDouble()));
    // Give both axes the same below-zero share so $0 and the grid lines sit
    // at the same height on both sides.
    final below = [
      -line.min / line.max,
      -bars.min / bars.max,
    ].reduce((a, b) => a > b ? a : b);
    final lineMinY = -below * line.max;
    final barMinY = -below * bars.max;
    final lineInterval = line.max / 4;
    final barInterval = bars.max / 4;
    final n = series.length;

    String dateLabel(int i) {
      final dt = DateTime.tryParse(series[i].closeTime);
      if (dt == null) return '';
      return '${dt.day.toString().padLeft(2, '0')} ${_monthName(dt.month)}';
    }

    // First, middle and last points, skipping any that repeat a date
    // already shown (several trades often close on the same day).
    final dateTicks = <int>{};
    final shownDates = <String>{};
    for (final i in {0, if (n > 2) (n - 1) ~/ 2, n - 1}) {
      if (shownDates.add(dateLabel(i))) dateTicks.add(i);
    }

    final labelStyle = AppTextStyles.bodyText.copyWith(
      fontSize: 9.sp,
      color: AppColors.textGrey,
    );
    Widget yLabel(double value, TitleMeta meta, {required bool left}) {
      final abs = value.abs();
      final amount =
          '${value < 0 ? '-' : ''}\$${abs.toStringAsFixed(abs == 0
              ? 0
              : abs < 1
              ? 2
              : abs < 10
              ? 1
              : 0)}';
      return Padding(
        padding:
            left ? EdgeInsets.only(right: 4.w) : EdgeInsets.only(left: 4.w),
        child: Text(amount, style: labelStyle),
      );
    }

    // The line chart is laid over the bar chart, so both reserve the same
    // title space; the line chart draws the left axis, the bar chart the rest.
    FlTitlesData titles({required bool forLine}) => FlTitlesData(
      topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
      leftTitles: AxisTitles(
        sideTitles: SideTitles(
          showTitles: true,
          reservedSize: 40,
          interval: lineInterval,
          getTitlesWidget:
              (value, meta) =>
                  forLine && _showCumulative
                      ? yLabel(value, meta, left: true)
                      : const SizedBox.shrink(),
        ),
      ),
      rightTitles: AxisTitles(
        sideTitles: SideTitles(
          showTitles: true,
          reservedSize: 40,
          interval: barInterval,
          getTitlesWidget:
              (value, meta) =>
                  !forLine && _showTrades
                      ? yLabel(value, meta, left: false)
                      : const SizedBox.shrink(),
        ),
      ),
      bottomTitles: AxisTitles(
        sideTitles: SideTitles(
          showTitles: true,
          reservedSize: 24,
          interval: 1,
          getTitlesWidget: (value, meta) {
            final i = value.round();
            if (forLine || value != i || i < 0 || i >= n) {
              return const SizedBox.shrink();
            }
            if (!dateTicks.contains(i)) return const SizedBox.shrink();
            return Padding(
              padding: EdgeInsets.only(top: 4.h),
              child: Text(dateLabel(i), style: labelStyle),
            );
          },
        ),
      ),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          TranslationUtils.tr('copy_trading_chart_source_disclaimer'),
          style: AppTextStyles.bodyText.copyWith(
            fontSize: 9.sp,
            color: AppColors.textGrey,
            fontWeight: FontWeight.w500,
          ),
        ),
        SizedBox(height: 6.h),
        Row(
          children: [
            _LegendItem(
              color: AppColors.primary,
              label: TranslationUtils.tr('master_details_screen_cumulative'),
              outlined: true,
              active: _showCumulative,
              onTap: () => setState(() => _showCumulative = !_showCumulative),
            ),
            SizedBox(width: 16.w),
            _LegendItem(
              color: AppColors.green.withValues(alpha: 0.60),
              label: TranslationUtils.tr('copy_trading_trade_pnl'),
              active: _showTrades,
              onTap: () => setState(() => _showTrades = !_showTrades),
            ),
          ],
        ),
        SizedBox(height: 8.h),
        SizedBox(
          height: 190.h,
          child: Stack(
            children: [
              Positioned.fill(
                child: BarChart(
                  BarChartData(
                    alignment: BarChartAlignment.spaceAround,
                    barGroups: barGroups,
                    borderData: FlBorderData(show: false),
                    gridData: FlGridData(
                      show: true,
                      drawVerticalLine: false,
                      horizontalInterval: barInterval,
                      getDrawingHorizontalLine:
                          (value) => FlLine(
                            color: AppColors.border.withValues(alpha: 0.35),
                            strokeWidth: 0.5,
                          ),
                    ),
                    titlesData: titles(forLine: false),
                    minY: barMinY,
                    maxY: bars.max,
                    barTouchData: BarTouchData(
                      touchTooltipData: BarTouchTooltipData(
                        getTooltipColor: (_) => AppColors.textPrimary,
                        tooltipBorderRadius: BorderRadius.circular(6),
                        fitInsideHorizontally: true,
                        fitInsideVertically: true,
                        getTooltipItem: (group, groupIndex, rod, rodIndex) {
                          final point = series[groupIndex];
                          final dt = DateTime.tryParse(point.closeTime);
                          final t =
                              dt == null
                                  ? point.closeTime
                                  : '${dateLabel(groupIndex)} ${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')}';
                          return BarTooltipItem(
                            '$t\n${TranslationUtils.tr('ct_tooltip_trade')}: \$${point.profit.toStringAsFixed(2)}\n${TranslationUtils.tr('ct_tooltip_cumulative')}: \$${point.cumulativeProfit.toStringAsFixed(2)}',
                            AppTextStyles.bodyText.copyWith(
                              fontSize: 10.sp,
                              color: AppColors.onColoredBackground,
                              fontWeight: FontWeight.w600,
                            ),
                          );
                        },
                      ),
                    ),
                    extraLinesData: ExtraLinesData(
                      horizontalLines: [
                        HorizontalLine(
                          y: 0,
                          color: AppColors.textGrey.withValues(alpha: 0.3),
                          strokeWidth: 1,
                          dashArray: [4, 4],
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              // spaceAround centres bar i at (i + 0.5) / n of the width, which
              // is x = i on a line chart spanning -0.5 .. n - 0.5.
              Positioned.fill(
                child: IgnorePointer(
                  child: LineChart(
                    LineChartData(
                      minX: -0.5,
                      maxX: n - 0.5,
                      minY: lineMinY,
                      maxY: line.max,
                      titlesData: titles(forLine: true),
                      gridData: const FlGridData(show: false),
                      borderData: FlBorderData(show: false),
                      lineTouchData: const LineTouchData(enabled: false),
                      lineBarsData: [
                        LineChartBarData(
                          show: _showCumulative,
                          spots: lineSpots,
                          isCurved: n > 2,
                          preventCurveOverShooting: true,
                          color: AppColors.primary,
                          barWidth: 2,
                          dotData: const FlDotData(show: false),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  String _monthName(int month) {
    const months = [
      '',
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec',
    ];
    return months[month.clamp(1, 12)];
  }
}

class _LegendItem extends StatelessWidget {
  final Color color;
  final String label;
  final bool outlined;
  final bool active;
  final VoidCallback? onTap;

  const _LegendItem({
    required this.color,
    required this.label,
    this.outlined = false,
    this.active = true,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Padding(
        padding: EdgeInsets.symmetric(vertical: 4.h),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 10,
              height: 10,
              decoration: BoxDecoration(
                color: outlined ? Colors.transparent : color,
                border: outlined ? Border.all(color: color, width: 1.5) : null,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            SizedBox(width: 4.w),
            Text(
              label,
              style: AppTextStyles.bodyText.copyWith(
                fontSize: 10.sp,
                color: AppColors.textGrey,
                fontWeight: FontWeight.w500,
                decoration: active ? null : TextDecoration.lineThrough,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ignore_for_file: unused_element
class _OrdersCard extends StatelessWidget {
  final CopyTradingMasterProfile profile;
  final CopyTradingMasterDetailsController controller;
  const _OrdersCard({required this.profile, required this.controller});

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: AppColors.card,
        borderRadius: BorderRadius.circular(14.r),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        children: [
          Obx(
            () => TabBar(
              labelColor: AppColors.textPrimary,
              unselectedLabelColor: AppColors.textGrey,
              indicatorColor: AppColors.primary,
              indicatorWeight: 2,
              tabs: [
                Tab(
                  text: TranslationUtils.trArgs(
                    'copy_trading_closed_orders_count',
                    {'count': '${controller.tradeHistory.length}'},
                  ),
                ),
                Tab(
                  text: TranslationUtils.trArgs(
                    'copy_trading_open_orders_count',
                    {
                      'count':
                          '${controller.profile.value?.openPositions.length ?? 0}',
                    },
                  ),
                ),
              ],
            ),
          ),
          SizedBox(
            height: 360.h,
            child: TabBarView(
              children: [
                Obx(
                  () => _OrdersTable(
                    items: controller.tradeHistory.toList(),
                    statusLabel: 'Closed',
                    isLoading: controller.isTradeHistoryLoading.value,
                    hasMore: controller.hasMoreTradeHistory.value,
                    isLoadingMore: controller.isLoadingMoreTradeHistory.value,
                    onLoadMore:
                        () => controller.loadTradeHistory(isLoadMore: true),
                  ),
                ),
                Obx(
                  () => _OrdersTable(
                    items: controller.profile.value?.openPositions ?? [],
                    statusLabel: 'Open',
                    isLoading: false,
                    hasMore: false,
                    isLoadingMore: false,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Maps the raw status value (kept untranslated because it drives the
/// `statusLabel.toLowerCase() == 'closed'` branches) onto a localized label.
String _statusDisplayLabel(String raw) =>
    raw.toLowerCase() == 'closed'
        ? TranslationUtils.tr('ticket_status_closed')
        : TranslationUtils.tr('ticket_status_open');

class _OrdersTable extends StatefulWidget {
  final List<CopyTradingTradeItem> items;
  final String statusLabel;
  final bool isLoading;
  final bool hasMore;
  final bool isLoadingMore;
  final VoidCallback? onLoadMore;

  const _OrdersTable({
    required this.items,
    required this.statusLabel,
    this.isLoading = false,
    this.hasMore = false,
    this.isLoadingMore = false,
    this.onLoadMore,
  });

  @override
  State<_OrdersTable> createState() => _OrdersTableState();
}

class _OrdersTableState extends State<_OrdersTable> {
  final ScrollController _scrollController = ScrollController();

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_onScroll);
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  void _onScroll() {
    if (_scrollController.position.pixels >=
        _scrollController.position.maxScrollExtent - 50) {
      if (widget.hasMore &&
          !widget.isLoadingMore &&
          widget.onLoadMore != null) {
        widget.onLoadMore!();
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    if (widget.isLoading) {
      return Center(child: CircularProgressIndicator(color: AppColors.primary));
    }
    if (widget.items.isEmpty) {
      return Center(
        child: Text(
          TranslationUtils.tr('master_details_screen_no_orders'),
          style: AppTextStyles.bodyText.copyWith(
            color: AppColors.textGrey,
            fontSize: 12.sp,
          ),
        ),
      );
    }

    return ListView.separated(
      controller: _scrollController,
      padding: EdgeInsets.fromLTRB(12.w, 12.h, 12.w, 12.h),
      itemCount: widget.items.length + (widget.hasMore ? 1 : 0),
      separatorBuilder: (_, __) => SizedBox(height: 10.h),
      itemBuilder: (context, index) {
        if (index == widget.items.length) {
          return Center(
            child: Padding(
              padding: EdgeInsets.symmetric(vertical: 8.h),
              child: SizedBox(
                width: 24.r,
                height: 24.r,
                child: CircularProgressIndicator(
                  color: AppColors.primary,
                  strokeWidth: 2,
                ),
              ),
            ),
          );
        }
        return _OrderCard(
          item: widget.items[index],
          statusLabel: widget.statusLabel,
        );
      },
    );
  }
}

class _OrderCard extends StatefulWidget {
  final CopyTradingTradeItem item;
  final String statusLabel;
  const _OrderCard({required this.item, required this.statusLabel});

  @override
  State<_OrderCard> createState() => _OrderCardState();
}

class _OrderCardState extends State<_OrderCard> {
  bool _expanded = false;

  bool isXAU(String symbol) =>
      symbol.toUpperCase().contains('XAU') ||
      symbol.toUpperCase().contains('GOLD');

  @override
  Widget build(BuildContext context) {
    final item = widget.item;
    final isBuy = item.side.toUpperCase() == 'BUY';
    final isProfit = item.profit >= 0;
    final sideColor = isBuy ? AppColors.green : AppColors.error;

    return GestureDetector(
      onTap: () => setState(() => _expanded = !_expanded),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeInOut,
        padding: EdgeInsets.all(12.r),
        decoration: BoxDecoration(
          color: AppColors.card,
          borderRadius: BorderRadius.circular(12.r),
          border: Border.all(color: AppColors.border),
        ),
        child: Column(
          children: [
            // ── Always-visible header row ──────────────────────────────
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Text(
                            item.symbol,
                            style: AppTextStyles.bodyText.copyWith(
                              fontSize: 14.sp,
                              fontWeight: FontWeight.w700,
                              color: AppColors.textPrimary,
                            ),
                          ),
                          SizedBox(width: 5.w),
                          Text(
                            '\u2013',
                            style: AppTextStyles.bodyText.copyWith(
                              fontSize: 14.sp,
                              fontWeight: FontWeight.w700,
                              color: AppColors.textGrey,
                            ),
                          ),
                          SizedBox(width: 5.w),
                          Text(
                            item.volume.toStringAsFixed(2),
                            style: AppTextStyles.bodyText.copyWith(
                              fontSize: 14.sp,
                              fontWeight: FontWeight.w700,
                              color: AppColors.textPrimary,
                            ),
                          ),
                          SizedBox(width: 10.w),
                          Container(
                            padding: EdgeInsets.symmetric(
                              horizontal: 8.w,
                              vertical: 4.h,
                            ),
                            decoration: BoxDecoration(
                              color: sideColor.withOpacity(0.12),
                              borderRadius: BorderRadius.circular(6.r),
                            ),
                            child: Text(
                              item.side.toUpperCase(),
                              style: AppTextStyles.bodyText.copyWith(
                                fontSize: 11.sp,
                                fontWeight: FontWeight.w700,
                                color: sideColor,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      '${isProfit ? '+' : ''}\$${item.profit.toStringAsFixed(2)}',
                      style: AppTextStyles.bodyText.copyWith(
                        fontSize: 14.sp,
                        fontWeight: FontWeight.w700,
                        color: isProfit ? AppColors.green : AppColors.error,
                      ),
                    ),
                  ],
                ),
                SizedBox(width: 8.w),
                AnimatedRotation(
                  duration: const Duration(milliseconds: 220),
                  turns: _expanded ? 0.5 : 0,
                  child: Icon(
                    Icons.keyboard_arrow_down,
                    color: AppColors.textGrey,
                    size: 20.r,
                  ),
                ),
              ],
            ),

            // ── Expanded details ──────────────────────────────────────
            if (_expanded) ...[
              SizedBox(height: 12.h),
              Divider(
                color: AppColors.border.withValues(alpha: 0.12),
                height: 1,
              ),
              SizedBox(height: 12.h),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: _TField(
                      label: TranslationUtils.tr('clients_tab_order_id'),
                      value: '#${item.id}',
                    ),
                  ),
                  const Spacer(),
                  Expanded(
                    flex: 2,
                    child: _TField(
                      label: TranslationUtils.tr('general_volume'),
                      value: item.volume.toStringAsFixed(2),
                    ),
                  ),
                ],
              ),
              SizedBox(height: 10.h),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: _TField(
                      label: TranslationUtils.tr('open_price'),
                      value: item.openPrice.toDouble().toStringAsFixed(
                        isXAU(item.symbol) ? 2 : 5,
                      ),
                    ),
                  ),
                  const Spacer(),
                  Expanded(
                    flex: 2,
                    child: _TField(
                      label: TranslationUtils.tr('copy_trading_opened'),
                      value: _formatTime(item.openTime),
                    ),
                  ),
                ],
              ),
              SizedBox(height: 10.h),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: _TField(
                      label:
                          widget.statusLabel.toLowerCase() == 'closed'
                              ? TranslationUtils.tr('close_price')
                              : TranslationUtils.tr('copy_trading_side'),
                      value:
                          widget.statusLabel.toLowerCase() == 'closed'
                              ? item.closePrice.toDouble().toStringAsFixed(
                                isXAU(item.symbol) ? 2 : 5,
                              )
                              : item.side.toUpperCase(),
                      valueColor:
                          widget.statusLabel.toLowerCase() == 'closed'
                              ? null
                              : sideColor,
                    ),
                  ),
                  const Spacer(),
                  Expanded(
                    flex: 2,
                    child: _TField(
                      label:
                          widget.statusLabel.toLowerCase() == 'closed'
                              ? TranslationUtils.tr('ticket_status_closed')
                              : TranslationUtils.tr('common_status'),
                      value:
                          widget.statusLabel.toLowerCase() == 'closed'
                              ? _formatTime(item.closeTime)
                              : _statusDisplayLabel(widget.statusLabel),
                    ),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }

  String _formatTime(String iso) {
    if (iso.isEmpty) return '-';
    final dt = DateTime.tryParse(iso);
    if (dt == null) return iso;
    final local = dt.toLocal();
    final two = (int n) => n.toString().padLeft(2, '0');
    return '${two(local.day)}/${two(local.month)}/${local.year} ${two(local.hour)}:${two(local.minute)}';
  }
}

class _TField extends StatelessWidget {
  final String label;
  final String value;
  final Color? valueColor;
  const _TField({required this.label, required this.value, this.valueColor});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: AppTextStyles.bodyText.copyWith(
            fontSize: 10.sp,
            color: AppColors.textGrey,
            fontWeight: FontWeight.w500,
          ),
        ),
        SizedBox(height: 2.h),
        Text(
          value,
          style: AppTextStyles.bodyText.copyWith(
            fontSize: 12.sp,
            fontWeight: FontWeight.w600,
            color: valueColor ?? AppColors.textPrimary,
          ),
        ),
      ],
    );
  }
}

class _ErrorState extends StatelessWidget {
  final String message;
  final VoidCallback onRetry;
  final bool isUnavailable;
  const _ErrorState({
    required this.message,
    required this.onRetry,
    this.isUnavailable = false,
  });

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
              ),
              child: Text(
                TranslationUtils.tr(
                  isUnavailable
                      ? 'copy_trading_back_to_masters'
                      : 'common_retry',
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ─────────────────────────── Strategy & risk disclosure ───────────────────────────

class _StrategyDisclosureCard extends StatelessWidget {
  final CopyTradingMasterProfile profile;
  const _StrategyDisclosureCard({required this.profile});

  @override
  Widget build(BuildContext context) {
    final strategy = profile.strategyDescription.trim();
    final hasStrategy = strategy.isNotEmpty;
    final risk = profile.riskInformation.trim();
    final hasRisk = risk.isNotEmpty;
    return Container(
      padding: EdgeInsets.fromLTRB(14.w, 14.h, 14.w, 16.h),
      decoration: BoxDecoration(
        color: AppColors.card,
        borderRadius: BorderRadius.circular(12.r),
        border: Border.all(color: AppColors.border, width: 1),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            TranslationUtils.tr(
              'master_details_screen_strategy_risk_disclosure',
            ),
            style: AppTextStyles.label.copyWith(
              fontSize: 14.sp,
              fontWeight: FontWeight.w700,
              color: AppColors.textPrimary,
            ),
          ),
          SizedBox(height: 10.h),
          Text(
            TranslationUtils.tr('copy_trading_strategy_upper'),
            style: AppTextStyles.caption.copyWith(
              fontSize: 10.sp,
              fontWeight: FontWeight.w700,
              color: AppColors.textGrey,
              letterSpacing: 0.5,
            ),
          ),
          SizedBox(height: 4.h),
          Text(
            hasStrategy
                ? strategy
                : TranslationUtils.tr(
                  'copy_trading_no_strategy_description_provided',
                ),
            style: AppTextStyles.bodyText.copyWith(
              fontSize: 12.sp,
              color: hasStrategy ? AppColors.textPrimary : AppColors.textGrey,
            ),
          ),
          if (hasRisk) ...[
            SizedBox(height: 12.h),
            Text(
              TranslationUtils.tr('copy_trading_risk_upper'),
              style: AppTextStyles.caption.copyWith(
                fontSize: 10.sp,
                fontWeight: FontWeight.w700,
                color: AppColors.textGrey,
                letterSpacing: 0.5,
              ),
            ),
            SizedBox(height: 4.h),
            Text(
              risk,
              style: AppTextStyles.bodyText.copyWith(
                fontSize: 12.sp,
                color: AppColors.textPrimary,
              ),
            ),
          ],
        ],
      ),
    );
  }
}
