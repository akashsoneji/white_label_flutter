import 'dart:async';

import 'package:flutter/material.dart';
import '../../../../constants/text_styles.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';

import 'package:get/get.dart';

import '../../../../constants/color.dart';
import '../../../../controllers/pmam/pmam_controller.dart';
import '../../../../models/pmam_model.dart';
import '../../../../routes/app_pages.dart';
import 'package:crm_app/services/language_service.dart';

/// Mobile-first "Explore Fund Managers" screen.
///
/// Hero KPI strip (Available Managers, Community AUM, Avg Gain, Avg
/// Commission) + filter chips + sort/view-mode controls + a list of manager
/// cards. Supports grid + list view, dark mode, pull-to-refresh.
class PmamExploreManagersScreen extends StatefulWidget {
  const PmamExploreManagersScreen({super.key, this.embedded = false});

  /// When true, the screen renders without its own Scaffold/AppBar so it can
  /// be embedded inside the PMAM main IndexedStack.
  final bool embedded;

  @override
  State<PmamExploreManagersScreen> createState() =>
      _PmamExploreManagersScreenState();
}

class _SearchOptionTile extends StatelessWidget {
  final PmamSearchOption option;
  final VoidCallback onTap;

  const _SearchOptionTile({required this.option, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: EdgeInsets.symmetric(horizontal: 14.w, vertical: 10.h),
        child: Row(
          children: [
            Container(
              width: 30.w,
              height: 30.w,
              decoration: BoxDecoration(
                color: AppColors.primary.withValues(alpha: 0.1),
                shape: BoxShape.circle,
              ),
              child: Icon(
                option.isPlan ? Icons.layers_rounded : Icons.person_rounded,
                size: 15.sp,
                color: AppColors.primary,
              ),
            ),
            SizedBox(width: 10.w),
            Expanded(
              child: Text(
                option.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: _ts(13.sp, FontWeight.w600, AppColors.textPrimary),
              ),
            ),
            if (option.subtitle.isNotEmpty) ...[
              SizedBox(width: 8.w),
              Flexible(
                child: Text(
                  option.subtitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: _ts(11.sp, FontWeight.w500, AppColors.textGrey),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _PmamExploreManagersScreenState extends State<PmamExploreManagersScreen> {
  final PmamController _c = Get.find<PmamController>();
  final TextEditingController _searchCtrl = TextEditingController();
  Timer? _searchDebounce;

  String _sortKey = 'gain'; // gain | aum | investors | commission
  bool _sortDesc = true;
  bool _gridView = true;
  String _filter = 'all'; // all | enrolled | low_fee | featured

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _c.loadExplorePlans();
    });
  }

  @override
  void dispose() {
    _searchDebounce?.cancel();
    _c.clearSearchOptions();
    _searchCtrl.dispose();
    super.dispose();
  }

  void _onSearchChanged(String value) {
    setState(() {});
    _searchDebounce?.cancel();
    _searchDebounce = Timer(
      const Duration(milliseconds: 400),
      () => _c.searchExploreOptions(value),
    );
  }

  /// Guide step 1: a picked manager / plan filters the plan table.
  void _pickOption(PmamSearchOption option) {
    FocusScope.of(context).unfocus();
    _searchDebounce?.cancel();
    _searchCtrl.clear();
    setState(() {});
    _c.applyExploreFilter(option);
  }

  // ── Derived data ──────────────────────────────────────────────────────────

  List<PmamExplorePlan> get _visible {
    var list = _c.explorePlans.toList();

    switch (_filter) {
      case 'enrolled':
        list = list.where((p) => p.isEnrolled).toList();
        break;
      case 'low_fee':
        list = list.where((p) => p.commissionPercentage <= 15).toList();
        break;
      case 'featured':
        list = list.where((p) => p.totalAum > 0).toList();
        break;
    }

    int cmp(PmamExplorePlan a, PmamExplorePlan b) {
      switch (_sortKey) {
        case 'aum':
          return a.totalAum.compareTo(b.totalAum);
        case 'investors':
          return a.activeInvestors.compareTo(b.activeInvestors);
        case 'commission':
          return a.commissionPercentage.compareTo(b.commissionPercentage);
        case 'gain':
        default:
          return a.profitPercentage.compareTo(b.profitPercentage);
      }
    }

    list.sort((a, b) => _sortDesc ? cmp(b, a) : cmp(a, b));
    return list;
  }

  // ── Build ─────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final body = Obx(() {
      final loading = _c.isExploreLoading.value;
      final error = _c.exploreError.value;
      // Read the filters so Obx rebuilds when they change.
      _c.exploreManagerFilter.value;
      _c.explorePlanFilter.value;
      return RefreshIndicator(
        color: AppColors.primary,
        onRefresh: _c.loadExplorePlans,
        child: CustomScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          slivers: [
            SliverToBoxAdapter(child: _buildHeroStrip()),
            SliverToBoxAdapter(child: _buildSearch()),
            SliverToBoxAdapter(child: _buildFilterRow()),
            SliverToBoxAdapter(child: _buildSortRow()),
            if (loading && _c.explorePlans.isEmpty)
              SliverFillRemaining(
                hasScrollBody: false,
                child: Center(
                  child: CircularProgressIndicator(color: AppColors.primary),
                ),
              )
            else if (error.isNotEmpty && _c.explorePlans.isEmpty)
              SliverFillRemaining(
                hasScrollBody: false,
                child: _buildError(error),
              )
            else if (_visible.isEmpty)
              SliverFillRemaining(hasScrollBody: false, child: _buildEmpty())
            else
              _gridView ? _buildGrid() : _buildList(),
            SliverToBoxAdapter(child: SizedBox(height: 24.h)),
          ],
        ),
      );
    });

    if (widget.embedded) return body;

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        backgroundColor: AppColors.card,
        elevation: 0,
        title: Text(
          TranslationUtils.tr(
            'pmam_explore_managers_screen_explore_fund_managers',
          ),
          style: AppTextStyles.bodyText.copyWith(
            color: AppColors.textPrimary,
            fontSize: 16.sp,
            fontWeight: FontWeight.w700,
          ),
        ),
        iconTheme: IconThemeData(color: AppColors.textPrimary),
      ),
      body: body,
    );
  }

  // ── Hero KPI strip ────────────────────────────────────────────────────────

  Widget _buildHeroStrip() {
    final list = _c.explorePlans;
    final total = list.length;
    final aum = list.fold<double>(0, (s, p) => s + p.totalAum);
    final gain =
        list.isEmpty
            ? 0.0
            : list.fold<double>(0, (s, p) => s + p.profitPercentage) /
                list.length;
    final commission =
        list.isEmpty
            ? 0.0
            : list.fold<double>(0, (s, p) => s + p.commissionPercentage) /
                list.length;

    final fg = AppColors.onColoredBackground;
    return Padding(
      padding: EdgeInsets.fromLTRB(12.w, 10.h, 12.w, 0),
      child: Container(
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
                    children: [
                      Icon(
                        Icons.account_balance_wallet_rounded,
                        size: 14.sp,
                        color: fg.withValues(alpha: 0.85),
                      ),
                      SizedBox(width: 6.w),
                      Expanded(
                        child: Text(
                          TranslationUtils.tr('pmam_community_aum'),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: _ts(
                            11.sp,
                            FontWeight.w600,
                            fg.withValues(alpha: 0.85),
                          ),
                        ),
                      ),
                      Container(
                        padding: EdgeInsets.symmetric(
                          horizontal: 8.w,
                          vertical: 3.h,
                        ),
                        decoration: BoxDecoration(
                          color: fg.withValues(alpha: 0.16),
                          borderRadius: BorderRadius.circular(20.r),
                        ),
                        child: Text(
                          TranslationUtils.tr('pmam_total_locked'),
                          style: _ts(9.sp, FontWeight.w600, fg),
                        ),
                      ),
                    ],
                  ),
                  SizedBox(height: 4.h),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: AlignmentDirectional.centerStart,
                    child: Text(
                      _fmtMoney(aum, compact: true),
                      style: _ts(
                        24.sp,
                        FontWeight.w800,
                        fg,
                        letterSpacing: -0.5,
                      ),
                    ),
                  ),
                  SizedBox(height: 10.h),
                  Container(
                    padding: EdgeInsets.symmetric(vertical: 8.h),
                    decoration: BoxDecoration(
                      color: fg.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(12.r),
                      border: Border.all(color: fg.withValues(alpha: 0.12)),
                    ),
                    child: IntrinsicHeight(
                      child: Row(
                        children: [
                          Expanded(
                            child: _HeroStat(
                              icon: Icons.grid_view_rounded,
                              label: TranslationUtils.tr(
                                'pmam_available_plans',
                              ),
                              value: '$total',
                              sub: TranslationUtils.tr('pmam_browse_all'),
                              color: fg,
                            ),
                          ),
                          _HeroDivider(color: fg),
                          Expanded(
                            child: _HeroStat(
                              icon:
                                  gain >= 0
                                      ? Icons.trending_up_rounded
                                      : Icons.trending_down_rounded,
                              label: TranslationUtils.tr('pmam_avg_gain'),
                              value:
                                  '${gain >= 0 ? '+' : ''}${gain.toStringAsFixed(2)}%',
                              sub: TranslationUtils.tr('portfolio_performance'),
                              color: fg,
                            ),
                          ),
                          _HeroDivider(color: fg),
                          Expanded(
                            child: _HeroStat(
                              icon: Icons.percent_rounded,
                              label: TranslationUtils.tr('pmam_avg_commission'),
                              value: '${commission.toStringAsFixed(2)}%',
                              sub: TranslationUtils.tr('pmam_platform_avg'),
                              color: fg,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ── Search ────────────────────────────────────────────────────────────────

  Widget _buildSearch() {
    return Padding(
      padding: EdgeInsets.fromLTRB(12.w, 10.h, 12.w, 2.h),
      child: Column(
        children: [
          _buildSearchField(),
          _buildActiveFilters(),
          Obx(() {
            final options = _c.searchOptions.toList();
            if (options.isEmpty || _searchCtrl.text.trim().isEmpty) {
              return const SizedBox.shrink();
            }
            return Container(
              margin: EdgeInsets.only(top: 8.h),
              decoration: BoxDecoration(
                color: AppColors.card,
                borderRadius: BorderRadius.circular(16.r),
                border: Border.all(color: AppColors.divider),
                boxShadow: [
                  BoxShadow(
                    color: AppColors.shadow,
                    blurRadius: 18,
                    offset: const Offset(0, 8),
                  ),
                ],
              ),
              clipBehavior: Clip.antiAlias,
              child: Column(
                children: [
                  for (var i = 0; i < options.length; i++) ...[
                    if (i > 0) Divider(height: 1, color: AppColors.divider),
                    _SearchOptionTile(
                      option: options[i],
                      onTap: () => _pickOption(options[i]),
                    ),
                  ],
                ],
              ),
            );
          }),
        ],
      ),
    );
  }

  Widget _buildSearchField() {
    final radius = BorderRadius.circular(12.r);
    return TextField(
      controller: _searchCtrl,
      onChanged: _onSearchChanged,
      style: _ts(12.sp, FontWeight.w500, AppColors.textPrimary),
      decoration: InputDecoration(
        isDense: true,
        hintText: TranslationUtils.tr(
          'pmam_explore_managers_screen_search_manager_name_or_code',
        ),
        hintStyle: _ts(12.sp, FontWeight.w400, AppColors.textGrey),
        prefixIcon: Icon(
          Icons.search_rounded,
          color: AppColors.textGrey,
          size: 18.sp,
        ),
        prefixIconConstraints: BoxConstraints(minWidth: 38.w),
        filled: true,
        fillColor: AppColors.iconBgTertiary,
        contentPadding: EdgeInsets.symmetric(vertical: 10.h),
        border: OutlineInputBorder(
          borderRadius: radius,
          borderSide: BorderSide.none,
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: radius,
          borderSide: BorderSide.none,
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: radius,
          borderSide: BorderSide(color: AppColors.primary, width: 1.4),
        ),
      ),
    );
  }

  /// Chips for the manager / plan filter currently applied to the table.
  Widget _buildActiveFilters() {
    return Obx(() {
      final manager = _c.exploreManagerFilter.value;
      final plan = _c.explorePlanFilter.value;
      if (manager == null && plan == null) return const SizedBox.shrink();
      return Padding(
        padding: EdgeInsets.only(top: 8.h),
        child: Wrap(
          spacing: 6.w,
          runSpacing: 6.h,
          children: [
            if (manager != null)
              _filterChip(
                Icons.person_outline,
                manager.title,
                () => _c.clearExploreFilter(plan: false),
              ),
            if (plan != null)
              _filterChip(
                Icons.layers_outlined,
                plan.title,
                () => _c.clearExploreFilter(plan: true),
              ),
          ],
        ),
      );
    });
  }

  Widget _filterChip(IconData icon, String label, VoidCallback onClear) {
    return InputChip(
      avatar: Icon(icon, size: 14.sp, color: AppColors.primary),
      label: Text(
        label,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: _ts(11.sp, FontWeight.w600, AppColors.textPrimary),
      ),
      backgroundColor: AppColors.primary.withValues(alpha: 0.08),
      side: BorderSide.none,
      shape: const StadiumBorder(),
      deleteIconColor: AppColors.primary,
      onDeleted: onClear,
      visualDensity: VisualDensity.compact,
    );
  }

  // ── Filter chips ──────────────────────────────────────────────────────────

  Widget _buildFilterRow() {
    final filters = [
      ('all', TranslationUtils.tr('common_all'), _c.explorePlans.length),
      (
        'enrolled',
        TranslationUtils.tr('dc_enrolled'),
        _c.explorePlans.where((p) => p.isEnrolled).length,
      ),
      (
        'low_fee',
        TranslationUtils.tr('pmam_low_fee'),
        _c.explorePlans.where((p) => p.commissionPercentage <= 15).length,
      ),
      (
        'featured',
        TranslationUtils.tr('chart_active'),
        _c.explorePlans.where((p) => p.totalAum > 0).length,
      ),
    ];
    return SizedBox(
      height: 30.h,
      child: ListView.separated(
        padding: EdgeInsets.symmetric(horizontal: 12.w),
        scrollDirection: Axis.horizontal,
        itemCount: filters.length,
        separatorBuilder: (_, __) => SizedBox(width: 6.w),
        itemBuilder: (_, i) {
          final (k, label, count) = filters[i];
          final selected = _filter == k;
          final fg =
              selected
                  ? AppColors.onColoredBackground
                  : AppColors.textSecondary;
          return GestureDetector(
            onTap: () => setState(() => _filter = k),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 220),
              curve: Curves.easeOutCubic,
              padding: EdgeInsetsDirectional.fromSTEB(11.w, 0, 5.w, 0),
              decoration: BoxDecoration(
                color: selected ? AppColors.primary : AppColors.iconBgTertiary,
                borderRadius: BorderRadius.circular(20.r),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    label,
                    style: _ts(
                      11.sp,
                      selected ? FontWeight.w700 : FontWeight.w600,
                      fg,
                    ),
                  ),
                  SizedBox(width: 6.w),
                  Container(
                    constraints: BoxConstraints(minWidth: 18.w),
                    padding: EdgeInsets.symmetric(
                      horizontal: 5.w,
                      vertical: 1.h,
                    ),
                    decoration: BoxDecoration(
                      color:
                          selected ? fg.withValues(alpha: 0.2) : AppColors.card,
                      borderRadius: BorderRadius.circular(10.r),
                    ),
                    child: Text(
                      '$count',
                      textAlign: TextAlign.center,
                      style: _ts(
                        9.sp,
                        FontWeight.w800,
                        selected ? fg : AppColors.textGrey,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  // ── Sort + view-mode ──────────────────────────────────────────────────────

  Widget _buildSortRow() {
    String sortLabel() {
      switch (_sortKey) {
        case 'aum':
          return TranslationUtils.tr('pmam_aum');
        case 'investors':
          return TranslationUtils.tr('pmam_nav_investors');
        case 'commission':
          return TranslationUtils.tr('general_commission');
        case 'gain':
        default:
          return TranslationUtils.tr('pmam_gain_percent');
      }
    }

    final pillRadius = BorderRadius.circular(10.r);
    return Padding(
      padding: EdgeInsets.fromLTRB(12.w, 8.h, 12.w, 0),
      child: Row(
        children: [
          Expanded(
            child: Align(
              alignment: AlignmentDirectional.centerStart,
              child: Material(
                color: AppColors.iconBgTertiary,
                borderRadius: pillRadius,
                child: InkWell(
                  borderRadius: pillRadius,
                  onTap: _showSortSheet,
                  child: Padding(
                    padding: EdgeInsets.symmetric(
                      horizontal: 10.w,
                      vertical: 6.h,
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.tune_rounded,
                          size: 14.sp,
                          color: AppColors.primary,
                        ),
                        SizedBox(width: 6.w),
                        Flexible(
                          child: Text.rich(
                            TextSpan(
                              children: [
                                TextSpan(
                                  text: '${TranslationUtils.tr('pmam_sort')}: ',
                                  style: _ts(
                                    11.sp,
                                    FontWeight.w500,
                                    AppColors.textGrey,
                                  ),
                                ),
                                TextSpan(
                                  text: sortLabel(),
                                  style: _ts(
                                    11.sp,
                                    FontWeight.w700,
                                    AppColors.textPrimary,
                                  ),
                                ),
                              ],
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        SizedBox(width: 6.w),
                        AnimatedRotation(
                          turns: _sortDesc ? 0 : 0.5,
                          duration: const Duration(milliseconds: 250),
                          child: Icon(
                            Icons.arrow_downward_rounded,
                            size: 14.sp,
                            color: AppColors.primary,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
          SizedBox(width: 8.w),
          Container(
            padding: EdgeInsets.all(2.w),
            decoration: BoxDecoration(
              color: AppColors.iconBgTertiary,
              borderRadius: pillRadius,
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                _viewModeBtn(true, Icons.grid_view_rounded),
                _viewModeBtn(false, Icons.view_agenda_rounded),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _viewModeBtn(bool grid, IconData icon) {
    final active = _gridView == grid;
    return GestureDetector(
      onTap: () => setState(() => _gridView = grid),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        curve: Curves.easeOut,
        padding: EdgeInsets.symmetric(horizontal: 8.w, vertical: 4.h),
        decoration: BoxDecoration(
          color:
              active
                  ? (AppColors.isDarkMode
                      ? AppColors.primary.withValues(alpha: 0.25)
                      : AppColors.card)
                  : Colors.transparent,
          borderRadius: BorderRadius.circular(8.r),
          boxShadow:
              active
                  ? [
                    BoxShadow(
                      color: AppColors.shadow,
                      blurRadius: 6,
                      offset: const Offset(0, 2),
                    ),
                  ]
                  : null,
        ),
        child: Icon(
          icon,
          size: 14.sp,
          color: active ? AppColors.primary : AppColors.textGrey,
        ),
      ),
    );
  }

  void _showSortSheet() {
    final options = [
      (
        'gain',
        TranslationUtils.tr('pmam_gain_percent'),
        Icons.trending_up_rounded,
      ),
      (
        'aum',
        TranslationUtils.tr('pmam_aum'),
        Icons.account_balance_wallet_rounded,
      ),
      (
        'investors',
        TranslationUtils.tr('pmam_nav_investors'),
        Icons.group_rounded,
      ),
      (
        'commission',
        TranslationUtils.tr('general_commission'),
        Icons.percent_rounded,
      ),
    ];
    showModalBottomSheet(
      context: context,
      backgroundColor: AppColors.card,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24.r)),
      ),
      builder:
          (_) => SafeArea(
            child: Padding(
              padding: EdgeInsets.fromLTRB(16.w, 10.h, 16.w, 8.h),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 40.w,
                    height: 4.h,
                    decoration: BoxDecoration(
                      color: AppColors.divider,
                      borderRadius: BorderRadius.circular(2.r),
                    ),
                  ),
                  SizedBox(height: 16.h),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          TranslationUtils.tr('instruments_screen_sort_by'),
                          style: _ts(
                            17.sp,
                            FontWeight.w800,
                            AppColors.textPrimary,
                          ),
                        ),
                      ),
                      Material(
                        color: AppColors.primary.withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(20.r),
                        child: InkWell(
                          borderRadius: BorderRadius.circular(20.r),
                          onTap: () {
                            setState(() => _sortDesc = !_sortDesc);
                            Navigator.pop(context);
                          },
                          child: Padding(
                            padding: EdgeInsets.symmetric(
                              horizontal: 12.w,
                              vertical: 7.h,
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  _sortDesc
                                      ? Icons.arrow_downward_rounded
                                      : Icons.arrow_upward_rounded,
                                  size: 14.sp,
                                  color: AppColors.primary,
                                ),
                                SizedBox(width: 4.w),
                                Text(
                                  _sortDesc
                                      ? TranslationUtils.tr(
                                        'pmam_highest_first',
                                      )
                                      : TranslationUtils.tr(
                                        'pmam_lowest_first',
                                      ),
                                  style: _ts(
                                    12.sp,
                                    FontWeight.w700,
                                    AppColors.primary,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                  SizedBox(height: 14.h),
                  ...options.map((o) {
                    final (k, label, icon) = o;
                    final selected = _sortKey == k;
                    final radius = BorderRadius.circular(14.r);
                    return Padding(
                      padding: EdgeInsets.only(bottom: 8.h),
                      child: Material(
                        color:
                            selected
                                ? AppColors.primary.withValues(alpha: 0.08)
                                : AppColors.surface,
                        borderRadius: radius,
                        child: InkWell(
                          borderRadius: radius,
                          onTap: () {
                            setState(() => _sortKey = k);
                            Navigator.pop(context);
                          },
                          child: Container(
                            padding: EdgeInsets.symmetric(
                              horizontal: 12.w,
                              vertical: 10.h,
                            ),
                            decoration: BoxDecoration(
                              borderRadius: radius,
                              border: Border.all(
                                color:
                                    selected
                                        ? AppColors.primary
                                        : Colors.transparent,
                              ),
                            ),
                            child: Row(
                              children: [
                                Container(
                                  width: 34.w,
                                  height: 34.w,
                                  decoration: BoxDecoration(
                                    color:
                                        selected
                                            ? AppColors.primary
                                            : AppColors.card,
                                    borderRadius: BorderRadius.circular(10.r),
                                  ),
                                  child: Icon(
                                    icon,
                                    size: 17.sp,
                                    color:
                                        selected
                                            ? AppColors.onColoredBackground
                                            : AppColors.textGrey,
                                  ),
                                ),
                                SizedBox(width: 12.w),
                                Expanded(
                                  child: Text(
                                    label,
                                    style: _ts(
                                      14.sp,
                                      selected
                                          ? FontWeight.w700
                                          : FontWeight.w500,
                                      AppColors.textPrimary,
                                    ),
                                  ),
                                ),
                                if (selected)
                                  Icon(
                                    Icons.check_circle_rounded,
                                    size: 20.sp,
                                    color: AppColors.primary,
                                  ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    );
                  }),
                ],
              ),
            ),
          ),
    );
  }

  // ── Plan cards ────────────────────────────────────────────────────────────

  /// Rows of cards sized by their content (not a fixed aspect ratio), so the
  /// card never leaves a gap under Invest or overflows at large text scales.
  Widget _buildGrid() {
    final plans = _visible;
    final columns = MediaQuery.sizeOf(context).width >= 600 ? 3 : 2;
    final rowCount = (plans.length / columns).ceil();
    return SliverPadding(
      padding: EdgeInsets.fromLTRB(12.w, 10.h, 12.w, 0),
      sliver: SliverList.separated(
        itemCount: rowCount,
        separatorBuilder: (_, __) => SizedBox(height: 10.h),
        itemBuilder: (_, row) {
          final cells = <Widget>[];
          for (var col = 0; col < columns; col++) {
            final index = row * columns + col;
            if (col > 0) cells.add(SizedBox(width: 10.w));
            cells.add(
              Expanded(
                child:
                    index < plans.length
                        ? _PlanCard(plan: plans[index], compact: true)
                        : const SizedBox.shrink(),
              ),
            );
          }
          return IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: cells,
            ),
          );
        },
      ),
    );
  }

  Widget _buildList() {
    final plans = _visible;
    return SliverPadding(
      padding: EdgeInsets.fromLTRB(12.w, 10.h, 12.w, 0),
      sliver: SliverList.separated(
        itemCount: plans.length,
        separatorBuilder: (_, __) => SizedBox(height: 10.h),
        itemBuilder: (_, i) => _PlanCard(plan: plans[i], compact: false),
      ),
    );
  }

  Widget _buildError(String message) {
    return Padding(
      padding: EdgeInsets.symmetric(horizontal: 24.w, vertical: 40.h),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            width: 76.w,
            height: 76.w,
            decoration: BoxDecoration(
              color: AppColors.error.withValues(alpha: 0.1),
              shape: BoxShape.circle,
            ),
            child: Icon(
              Icons.cloud_off_rounded,
              size: 34.sp,
              color: AppColors.error,
            ),
          ),
          SizedBox(height: 16.h),
          Text(
            message,
            textAlign: TextAlign.center,
            style: _ts(13.sp, FontWeight.w500, AppColors.textPrimary),
          ),
          SizedBox(height: 16.h),
          FilledButton.icon(
            onPressed: _c.loadExplorePlans,
            style: FilledButton.styleFrom(
              backgroundColor: AppColors.primary,
              foregroundColor: AppColors.onColoredBackground,
              shape: const StadiumBorder(),
            ),
            icon: const Icon(Icons.refresh_rounded),
            label: Text(TranslationUtils.tr('common_retry')),
          ),
        ],
      ),
    );
  }

  Widget _buildEmpty() {
    return Padding(
      padding: EdgeInsets.symmetric(horizontal: 24.w, vertical: 40.h),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            width: 84.w,
            height: 84.w,
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  AppColors.primary.withValues(alpha: 0.18),
                  AppColors.primary.withValues(alpha: 0.04),
                ],
              ),
              shape: BoxShape.circle,
            ),
            child: Icon(
              Icons.travel_explore_rounded,
              size: 40.sp,
              color: AppColors.primary,
            ),
          ),
          SizedBox(height: 16.h),
          Text(
            TranslationUtils.tr(
              'pmam_explore_managers_screen_no_managers_found',
            ),
            style: _ts(16.sp, FontWeight.w800, AppColors.textPrimary),
          ),
          SizedBox(height: 6.h),
          Text(
            TranslationUtils.tr(
              'pmam_explore_managers_screen_try_adjusting_your_filters_or_search',
            ),
            textAlign: TextAlign.center,
            style: _ts(13.sp, FontWeight.w400, AppColors.textGrey),
          ),
        ],
      ),
    );
  }
}

// ── Plan card widget (one row of plans/datatable) ──────────────────────────

class _PlanCard extends StatelessWidget {
  const _PlanCard({required this.plan, required this.compact});

  final PmamExplorePlan plan;
  final bool compact;

  String get _initials {
    final name = plan.managerName.trim();
    if (name.isEmpty) return '?';
    final parts = name.split(RegExp(r'\s+'));
    if (parts.length == 1) return parts.first.substring(0, 1).toUpperCase();
    return (parts.first.substring(0, 1) + parts.last.substring(0, 1))
        .toUpperCase();
  }

  /// `risk_score` from the API (1 when the manager did not set one).
  ({int score, String label, Color fg}) get _risk {
    final score = plan.riskScore.clamp(1, 4);
    final fg = switch (score) {
      4 => AppColors.error,
      3 => AppColors.warning,
      2 => AppColors.primary,
      _ => AppColors.green,
    };
    return (
      score: score,
      label: TranslationUtils.tr('pmam_risk_$score'),
      fg: fg,
    );
  }

  String get _planName => plan.planName.isEmpty ? '—' : plan.planName;

  String get _managerName =>
      plan.managerName.isEmpty ? plan.managerCode : plan.managerName;

  String _activeFor() {
    final raw = plan.memberSince;
    if (raw == null || raw.isEmpty) return TranslationUtils.tr('chart_active');
    final d = DateTime.tryParse(raw);
    if (d == null) return TranslationUtils.tr('chart_active');
    final days = DateTime.now().difference(d).inDays;
    if (days <= 0) return TranslationUtils.tr('ibm_new');
    if (days < 30) {
      return TranslationUtils.trArgs('pmam_active_days', {'days': '$days'});
    }
    if (days < 365) {
      return TranslationUtils.trArgs('pmam_active_months', {
        'months': '${(days / 30).floor()}',
      });
    }
    return TranslationUtils.trArgs('pmam_active_years', {
      'years': '${(days / 365).floor()}',
    });
  }

  void _openProfile() {
    Get.toNamed(
      AppPages.PMAM_FUND_MANAGER_VIEW,
      arguments: {'manager_code': plan.managerCode, 'plan_id': plan.id},
    );
  }

  @override
  Widget build(BuildContext context) {
    final gain = plan.profitPercentage;
    final gainColor =
        gain > 0
            ? AppColors.green
            : gain < 0
            ? AppColors.error
            : AppColors.textPrimary;
    final gainText = '${gain >= 0 ? '+' : ''}${gain.toStringAsFixed(2)}%';
    final radius = BorderRadius.circular(16.r);

    return DecoratedBox(
      decoration: BoxDecoration(
        color: AppColors.card,
        borderRadius: radius,
        border: Border.all(color: AppColors.divider),
        boxShadow: [
          BoxShadow(
            color: AppColors.shadow,
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          onTap: _openProfile,
          borderRadius: radius,
          child: Padding(
            padding: EdgeInsets.all(10.w),
            child:
                compact
                    ? _compactBody(gainText, gainColor)
                    : _wideBody(gainText, gainColor),
          ),
        ),
      ),
    );
  }

  /// Grid cell: stacked layout so names and labels are not squeezed.
  Widget _compactBody(String gainText, Color gainColor) {
    final risk = _risk;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _ManagerAvatar(initials: _initials, size: 30.w),
            const Spacer(),
            if (!plan.isEnrolled)
              _RiskBadge(score: risk.score, label: risk.label, color: risk.fg),
          ],
        ),
        SizedBox(height: 8.h),
        Text(
          _planName,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: _ts(
            12.5.sp,
            FontWeight.w800,
            AppColors.textPrimary,
            height: 1.2,
          ),
        ),
        SizedBox(height: 2.h),
        Text(
          _managerName,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: _ts(10.5.sp, FontWeight.w600, AppColors.textGreyLight),
        ),
        SizedBox(height: 3.h),
        _ActiveTag(text: _activeFor()),
        SizedBox(height: 8.h),
        _GainPanel(
          label: TranslationUtils.tr('copy_trading_total_gain'),
          value: gainText,
          color: gainColor,
          gain: plan.profitPercentage,
        ),
        SizedBox(height: 8.h),
        _StatRow(
          label: TranslationUtils.tr('pmam_max_drawdown_caps'),
          value: '-${plan.maxDrawdown.abs().toStringAsFixed(2)}%',
          color: AppColors.error,
        ),
        SizedBox(height: 4.h),
        _StatRow(
          label: TranslationUtils.tr('pmam_aum'),
          value: _fmtMoney(plan.totalAum, compact: true),
          color: AppColors.textPrimary,
        ),
        SizedBox(height: 4.h),
        _StatRow(
          label: TranslationUtils.tr('pmam_min_investment_caps'),
          value: _fmtMoney(plan.minimumInvestment, compact: true),
          color: AppColors.textPrimary,
          bold: true,
        ),
        SizedBox(height: 8.h),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Flexible(
              child: _FeeChip(
                value: '${plan.commissionPercentage.toStringAsFixed(0)}%',
              ),
            ),
            if (!plan.hideInvestors) _InvestorsTag(count: plan.activeInvestors),
          ],
        ),
        const Spacer(),
        SizedBox(height: 8.h),
        _actionButton(expand: true),
      ],
    );
  }

  /// List row: header + one metric strip + footer actions.
  Widget _wideBody(String gainText, Color gainColor) {
    final risk = _risk;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            _ManagerAvatar(initials: _initials, size: 36.w),
            SizedBox(width: 10.w),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    _planName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: _ts(13.sp, FontWeight.w800, AppColors.textPrimary),
                  ),
                  SizedBox(height: 2.h),
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          _managerName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: _ts(
                            11.sp,
                            FontWeight.w600,
                            AppColors.textGreyLight,
                          ),
                        ),
                      ),
                      SizedBox(width: 8.w),
                      _ActiveTag(text: _activeFor()),
                    ],
                  ),
                ],
              ),
            ),
            SizedBox(width: 8.w),
            _RiskBadge(score: risk.score, label: risk.label, color: risk.fg),
          ],
        ),
        SizedBox(height: 10.h),
        Container(
          padding: EdgeInsets.symmetric(vertical: 8.h, horizontal: 2.w),
          decoration: BoxDecoration(
            color: AppColors.primary.withValues(
              alpha: AppColors.isDarkMode ? 0.12 : 0.05,
            ),
            borderRadius: BorderRadius.circular(12.r),
          ),
          child: IntrinsicHeight(
            child: Row(
              children: [
                Expanded(
                  child: _MetricCell(
                    label: TranslationUtils.tr('copy_trading_total_gain'),
                    value: gainText,
                    color: gainColor,
                  ),
                ),
                const _MetricDivider(),
                Expanded(
                  child: _MetricCell(
                    label: TranslationUtils.tr('pmam_max_drawdown_caps'),
                    value: '-${plan.maxDrawdown.abs().toStringAsFixed(2)}%',
                    color: AppColors.error,
                  ),
                ),
                const _MetricDivider(),
                Expanded(
                  child: _MetricCell(
                    label: TranslationUtils.tr('pmam_aum'),
                    value: _fmtMoney(plan.totalAum, compact: true),
                    color: AppColors.textPrimary,
                  ),
                ),
                const _MetricDivider(),
                Expanded(
                  child: _MetricCell(
                    label: TranslationUtils.tr('pmam_min_investment_caps'),
                    value: _fmtMoney(plan.minimumInvestment, compact: true),
                    color: AppColors.textPrimary,
                  ),
                ),
              ],
            ),
          ),
        ),
        SizedBox(height: 10.h),
        Row(
          children: [
            _FeeChip(value: '${plan.commissionPercentage.toStringAsFixed(0)}%'),
            if (!plan.hideInvestors) ...[
              SizedBox(width: 10.w),
              _InvestorsTag(count: plan.activeInvestors),
            ],
            const Spacer(),
            _actionButton(expand: false),
          ],
        ),
      ],
    );
  }

  /// `is_enrolled` → "Invested" (opens My Investments) instead of Invest.
  Widget _actionButton({required bool expand}) {
    final invested = plan.isEnrolled;
    final fg = invested ? AppColors.pureWhite : AppColors.onColoredBackground;
    final radius = BorderRadius.circular(10.r);
    return Material(
      color: invested ? AppColors.green : AppColors.primary,
      borderRadius: radius,
      child: InkWell(
        onTap:
            invested
                ? () => Get.toNamed(
                  Routes.PMAM_MY_INVESTMENT,
                  arguments: {'managerCode': plan.managerCode},
                )
                : _openProfile,
        borderRadius: radius,
        child: Padding(
          padding: EdgeInsets.symmetric(
            horizontal: expand ? 0 : 14.w,
            vertical: 7.h,
          ),
          child: Row(
            mainAxisSize: expand ? MainAxisSize.max : MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                invested
                    ? Icons.check_circle_rounded
                    : Icons.trending_up_rounded,
                size: 13.sp,
                color: fg,
              ),
              SizedBox(width: 5.w),
              Text(
                invested
                    ? TranslationUtils.tr('pmam_invested')
                    : TranslationUtils.tr('pmam_invest'),
                style: _ts(11.sp, FontWeight.w700, fg),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ── Small building blocks ──────────────────────────────────────────────────

class _GlowCircle extends StatelessWidget {
  const _GlowCircle({required this.size, required this.color});

  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: color.withValues(alpha: 0.08),
      ),
    );
  }
}

class _HeroStat extends StatelessWidget {
  const _HeroStat({
    required this.icon,
    required this.label,
    required this.value,
    required this.sub,
    required this.color,
  });

  final IconData icon;
  final String label;
  final String value;
  final String sub;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.symmetric(horizontal: 6.w),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: 11.sp, color: color.withValues(alpha: 0.85)),
              SizedBox(width: 3.w),
              Flexible(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    value,
                    style: _ts(13.5.sp, FontWeight.w800, color),
                  ),
                ),
              ),
            ],
          ),
          SizedBox(height: 2.h),
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: _ts(9.sp, FontWeight.w600, color.withValues(alpha: 0.85)),
          ),
          Text(
            sub,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: _ts(8.sp, FontWeight.w500, color.withValues(alpha: 0.6)),
          ),
        ],
      ),
    );
  }
}

class _HeroDivider extends StatelessWidget {
  const _HeroDivider({required this.color});

  final Color color;

  @override
  Widget build(BuildContext context) {
    return VerticalDivider(
      width: 1,
      thickness: 1,
      indent: 4.h,
      endIndent: 4.h,
      color: color.withValues(alpha: 0.18),
    );
  }
}

class _ManagerAvatar extends StatelessWidget {
  const _ManagerAvatar({required this.initials, required this.size});

  final String initials;
  final double size;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(size * 0.32),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            AppColors.primary.withValues(alpha: 0.22),
            AppColors.primary.withValues(alpha: 0.06),
          ],
        ),
        border: Border.all(color: AppColors.primary.withValues(alpha: 0.18)),
      ),
      child: Text(
        initials,
        style: _ts(size * 0.34, FontWeight.w800, AppColors.primary),
      ),
    );
  }
}

/// Risk label with a 4-step signal meter for the `risk_score`.
class _RiskBadge extends StatelessWidget {
  const _RiskBadge({
    required this.score,
    required this.label,
    required this.color,
  });

  final int score;
  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.symmetric(horizontal: 6.w, vertical: 3.h),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(7.r),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              for (var i = 0; i < 4; i++)
                Container(
                  width: 2.5.w,
                  height: (3 + i * 2).h,
                  margin: EdgeInsetsDirectional.only(end: 1.5.w),
                  decoration: BoxDecoration(
                    color: i < score ? color : color.withValues(alpha: 0.25),
                    borderRadius: BorderRadius.circular(1.r),
                  ),
                ),
            ],
          ),
          SizedBox(width: 4.w),
          Text(
            label,
            style: _ts(8.5.sp, FontWeight.w800, color, letterSpacing: 0.3),
          ),
        ],
      ),
    );
  }
}

class _ActiveTag extends StatelessWidget {
  const _ActiveTag({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 6.w,
          height: 6.w,
          decoration: BoxDecoration(
            color: AppColors.green,
            shape: BoxShape.circle,
          ),
        ),
        SizedBox(width: 5.w),
        Text(
          text,
          maxLines: 1,
          style: _ts(9.5.sp, FontWeight.w500, AppColors.textGrey),
        ),
      ],
    );
  }
}

class _GainPanel extends StatelessWidget {
  const _GainPanel({
    required this.label,
    required this.value,
    required this.color,
    required this.gain,
  });

  final String label;
  final String value;
  final Color color;
  final double gain;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: EdgeInsets.symmetric(horizontal: 8.w, vertical: 6.h),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(10.r),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: _ts(9.sp, FontWeight.w600, AppColors.textGrey),
          ),
          SizedBox(height: 1.h),
          Row(
            children: [
              Icon(
                gain > 0
                    ? Icons.trending_up_rounded
                    : gain < 0
                    ? Icons.trending_down_rounded
                    : Icons.trending_flat_rounded,
                size: 14.sp,
                color: color,
              ),
              SizedBox(width: 4.w),
              Expanded(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: AlignmentDirectional.centerStart,
                  child: Text(value, style: _ts(14.sp, FontWeight.w800, color)),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _StatRow extends StatelessWidget {
  const _StatRow({
    required this.label,
    required this.value,
    required this.color,
    this.bold = false,
  });

  final String label;
  final String value;
  final Color color;
  final bool bold;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: Text(
            label,
            maxLines: 2,
            style: _ts(
              8.5.sp,
              FontWeight.w600,
              AppColors.textGrey,
              letterSpacing: 0.3,
            ),
          ),
        ),
        SizedBox(width: 6.w),
        Text(
          value,
          style: _ts(11.sp, bold ? FontWeight.w800 : FontWeight.w700, color),
        ),
      ],
    );
  }
}

class _MetricCell extends StatelessWidget {
  const _MetricCell({
    required this.label,
    required this.value,
    required this.color,
  });

  final String label;
  final String value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.symmetric(horizontal: 4.w),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Text(
            label,
            maxLines: 2,
            textAlign: TextAlign.center,
            style: _ts(
              8.5.sp,
              FontWeight.w600,
              AppColors.textGrey,
              letterSpacing: 0.3,
              height: 1.2,
            ),
          ),
          SizedBox(height: 4.h),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(value, style: _ts(13.sp, FontWeight.w800, color)),
          ),
        ],
      ),
    );
  }
}

class _MetricDivider extends StatelessWidget {
  const _MetricDivider();

  @override
  Widget build(BuildContext context) {
    return VerticalDivider(
      width: 1,
      thickness: 1,
      indent: 4,
      endIndent: 4,
      color: AppColors.divider,
    );
  }
}

class _FeeChip extends StatelessWidget {
  const _FeeChip({required this.value});

  final String value;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.symmetric(horizontal: 6.w, vertical: 3.h),
      decoration: BoxDecoration(
        color: AppColors.primary.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(7.r),
      ),
      child: Text.rich(
        TextSpan(
          children: [
            TextSpan(
              text:
                  '${TranslationUtils.tr('pmam_explore_managers_screen_fee')} ',
              style: _ts(9.5.sp, FontWeight.w500, AppColors.textGrey),
            ),
            TextSpan(
              text: value,
              style: _ts(9.5.sp, FontWeight.w800, AppColors.primary),
            ),
          ],
        ),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
    );
  }
}

class _InvestorsTag extends StatelessWidget {
  const _InvestorsTag({required this.count});

  final int count;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(Icons.group_rounded, size: 12.sp, color: AppColors.textGrey),
        SizedBox(width: 3.w),
        Text(
          '$count',
          style: _ts(10.sp, FontWeight.w700, AppColors.textPrimary),
        ),
      ],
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

String _fmtMoney(double v, {bool compact = false}) {
  if (compact) {
    if (v.abs() >= 1000000) return '\$${(v / 1000000).toStringAsFixed(1)}M';
    if (v.abs() >= 1000) return '\$${(v / 1000).toStringAsFixed(1)}K';
  }
  return '\$${v.toStringAsFixed(2)}';
}
