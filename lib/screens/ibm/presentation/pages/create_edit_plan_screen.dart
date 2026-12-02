import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:get/get.dart';
import 'package:crm_app/constants/color.dart';
import 'package:crm_app/screens/ibm/data/ibm_api_provider.dart';
import 'package:crm_app/screens/ibm/view_models/ibm_controller.dart';
import 'package:crm_app/services/language_service.dart';
import 'package:crm_app/widgets/custom_toast.dart';

const int _maxPlanNameLength = 150;

/// Name for a duplicated plan: `name (copy)`, cut so it stays within 150 chars.
/// [copyWord] is the translated word for "copy".
@visibleForTesting
String partnerPlanCopyName(String name, {String copyWord = 'copy'}) {
  final suffix = ' ($copyWord)';
  final base = name.trim();
  final room = _maxPlanNameLength - suffix.length;
  return '${base.length > room ? base.substring(0, room).trimRight() : base}'
      '$suffix';
}

// iconBgTertiary equals the card colour in dark mode, so tint the text colour.
Color get _mutedFill => AppColors.textPrimary.withValues(alpha: 0.06);

@visibleForTesting
bool isPartnerPlanNameTaken(String name, Iterable<String> existingNames) {
  final wanted = name.trim().toLowerCase();
  return existingNames.any((n) => n.trim().toLowerCase() == wanted);
}

class CreateEditPlanScreen extends StatefulWidget {
  final int? planId;
  final bool readOnly;

  /// Opens in create mode, pre-filled with a copy of this plan.
  final int? duplicateFromPlanId;

  /// Names of the IB's current plans; a new plan may not reuse one of them.
  final List<String> existingPlanNames;

  const CreateEditPlanScreen({
    super.key,
    this.planId,
    this.readOnly = false,
    this.duplicateFromPlanId,
    this.existingPlanNames = const [],
  });

  @override
  State<CreateEditPlanScreen> createState() => _CreateEditPlanScreenState();
}

class _CreateEditPlanScreenState extends State<CreateEditPlanScreen>
    with SingleTickerProviderStateMixin {
  final _formKey = GlobalKey<FormState>();
  final TextEditingController _nameController = TextEditingController();
  final TextEditingController _descController = TextEditingController();

  late TabController _tabController;
  bool _isLoading = true;
  bool _isSubmitting = false;
  String? _error;

  bool _isActive = true;

  // Storing the API caps (available groups and max rates)
  List<dynamic> _availableCaps = [];

  // Storing the user's selected groups and rates.
  // Format: group_id -> { 'rates': {catId: rate}, 'symbol_rates': {symId: rate}, 'blocked': [symId], 'expanded': bool }
  final Map<int, Map<String, dynamic>> _selectedGroups = {};

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
    _tabController.addListener(() {
      if (mounted) setState(() {});
    });
    _fetchData();
  }

  Future<void> _fetchData() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });

    try {
      final sourcePlanId = widget.planId ?? widget.duplicateFromPlanId;
      if (sourcePlanId != null) {
        // Edit mode, or create mode pre-filled from the plan being duplicated
        final res = await IbmApiProvider().getPartnerPlanDetail(sourcePlanId);
        if (res.success && res.data != null) {
          _parseData(res.data);
        } else {
          _error =
              res.message ??
              TranslationUtils.tr('ibm_failed_to_load_plan_details');
        }
      } else {
        // Create Mode
        final res = await IbmApiProvider().getPartnerPlanTemplate();
        if (res.success && res.data != null) {
          _parseData(res.data);
        } else {
          // If template returns null or error, fallback to building from groups
          _fallbackDefaultCaps();
        }
      }
    } catch (e) {
      _fallbackDefaultCaps();
    } finally {
      if (mounted) {
        if (_availableCaps.isEmpty) {
          _fallbackDefaultCaps();
        }
        setState(() {
          _isLoading = false;
        });
      }
    }
  }

  void _fallbackDefaultCaps() {
    if (_availableCaps.isNotEmpty) return;
    _availableCaps = [
      {
        'group_id': 1,
        'name': 'Standard',
        'categories': [
          {
            'category_id': 1,
            'name': 'Forex / Currency',
            'max_rate': 10.0,
            'max_allowed': 10.0,
          },
          {
            'category_id': 2,
            'name': 'Metals / Commodities',
            'max_rate': 10.0,
            'max_allowed': 10.0,
          },
          {
            'category_id': 3,
            'name': 'Indices',
            'max_rate': 5.0,
            'max_allowed': 5.0,
          },
          {
            'category_id': 4,
            'name': 'Crypto',
            'max_rate': 15.0,
            'max_allowed': 15.0,
          },
        ],
      },
      {
        'group_id': 2,
        'name': 'PRO',
        'categories': [
          {
            'category_id': 1,
            'name': 'Forex / Currency',
            'max_rate': 8.0,
            'max_allowed': 8.0,
          },
          {
            'category_id': 2,
            'name': 'Metals / Commodities',
            'max_rate': 8.0,
            'max_allowed': 8.0,
          },
          {
            'category_id': 3,
            'name': 'Indices',
            'max_rate': 4.0,
            'max_allowed': 4.0,
          },
          {
            'category_id': 4,
            'name': 'Crypto',
            'max_rate': 10.0,
            'max_allowed': 10.0,
          },
        ],
      },
      {
        'group_id': 3,
        'name': 'PRO 25',
        'categories': [
          {
            'category_id': 1,
            'name': 'Forex / Currency',
            'max_rate': 6.0,
            'max_allowed': 6.0,
          },
          {
            'category_id': 2,
            'name': 'Metals / Commodities',
            'max_rate': 6.0,
            'max_allowed': 6.0,
          },
        ],
      },
      {
        'group_id': 4,
        'name': 'Standard 30',
        'categories': [
          {
            'category_id': 1,
            'name': 'Forex / Currency',
            'max_rate': 10.0,
            'max_allowed': 10.0,
          },
          {
            'category_id': 2,
            'name': 'Metals / Commodities',
            'max_rate': 10.0,
            'max_allowed': 10.0,
          },
        ],
      },
    ];
  }

  final Map<String, int> _symbolNameToId = {};
  final Map<int, String> _symbolIdToName = {};

  void _parseData(dynamic rawData) {
    if (rawData == null) return;
    Map<String, dynamic> payload = {};
    if (rawData is Map) {
      payload = Map<String, dynamic>.from(rawData);
    }
    if (payload['data'] is Map) {
      payload = Map<String, dynamic>.from(payload['data']);
    }

    // Parse symbol catalogue
    if (payload['symbol_catalogue'] is Map &&
        payload['symbol_catalogue']['names'] is Map) {
      final names = payload['symbol_catalogue']['names'] as Map;
      names.forEach((k, v) {
        final id = int.tryParse(k.toString());
        final name = v.toString().toUpperCase();
        if (id != null) {
          _symbolNameToId[name] = id;
          _symbolIdToName[id] = name;
        }
      });
    }

    if (widget.planId != null || widget.duplicateFromPlanId != null) {
      final planData =
          payload['plan'] is Map ? payload['plan'] as Map : payload;
      final planName =
          planData['name']?.toString() ??
          planData['plan_name']?.toString() ??
          '';
      _nameController.text =
          widget.duplicateFromPlanId != null
              ? partnerPlanCopyName(
                planName,
                copyWord: TranslationUtils.tr('ibm_copy_word'),
              )
              : planName;
      _descController.text = planData['description']?.toString() ?? '';
      _isActive =
          planData['is_active'] == true ||
          planData['is_active'] == 1 ||
          planData['is_active'] == null;
    }

    // Parse selected/draft groups
    final draftList =
        payload['draft'] ?? payload['groups'] ?? payload['plan_groups'] ?? [];
    if (draftList is List) {
      for (var group in draftList) {
        if (group is! Map) continue;
        int groupId =
            int.tryParse(
              (group['group_id'] ?? group['id'] ?? group['plan_group_id'] ?? 0)
                  .toString(),
            ) ??
            0;
        int planGroupId =
            int.tryParse((group['plan_group_id'] ?? groupId).toString()) ??
            groupId;
        if (groupId != 0) {
          final ratesMap = <String, dynamic>{};
          if (group['rates'] is Map) {
            (group['rates'] as Map).forEach(
              (k, v) => ratesMap[k.toString()] = v,
            );
          } else if (group['categories'] is List) {
            for (var c in group['categories']) {
              if (c is Map) {
                final catId =
                    (c['symbol_category_id'] ??
                            c['category_id'] ??
                            c['id'] ??
                            '')
                        .toString();
                final rate = c['rate'] ?? c['given'] ?? c['amount'] ?? 0;
                ratesMap[catId] = rate;
              }
            }
          }

          final symRatesMap = <String, dynamic>{};
          if (group['symbol_rates'] is Map) {
            (group['symbol_rates'] as Map).forEach(
              (k, v) => symRatesMap[k.toString()] = v,
            );
          } else if (group['symbols'] is List) {
            for (var s in group['symbols']) {
              if (s is Map) {
                final symId = (s['symbol_id'] ?? s['id'] ?? '').toString();
                final rate = s['rate'] ?? s['given'] ?? s['amount'] ?? 0;
                symRatesMap[symId] = rate;
              }
            }
          }

          // Parse blocked symbols and convert to readable names or ids
          final blockedList = <dynamic>[];
          if (group['blocked_symbol_ids'] is List) {
            for (var item in group['blocked_symbol_ids']) {
              final id = int.tryParse(item.toString());
              if (id != null && _symbolIdToName.containsKey(id)) {
                blockedList.add(_symbolIdToName[id]);
              } else {
                blockedList.add(item.toString());
              }
            }
          }

          _selectedGroups[groupId] = {
            'plan_group_id': planGroupId,
            'rates': ratesMap,
            'symbol_rates': symRatesMap,
            'blocked': blockedList,
            if (group['show_to_downline'] != null)
              'show_to_downline':
                  group['show_to_downline'] == true ||
                  group['show_to_downline'] == 1,
            'expanded': true, // Auto-expand pre-selected groups
          };
        }
      }
    }

    // Parse available groups and maximum rates
    if (payload['caps'] is List) {
      _availableCaps = List.from(payload['caps']);
      // Also check if any group in caps has given rates
      for (var cap in _availableCaps) {
        if (cap is! Map) continue;
        int gId =
            int.tryParse((cap['group_id'] ?? cap['id'] ?? 0).toString()) ?? 0;
        if (gId != 0 && !_selectedGroups.containsKey(gId)) {
          bool hasGiven = false;
          final rMap = <String, dynamic>{};
          if (cap['categories'] is List) {
            for (var c in cap['categories']) {
              if (c is Map && c['given'] != null) {
                final catId =
                    (c['symbol_category_id'] ??
                            c['category_id'] ??
                            c['id'] ??
                            '')
                        .toString();
                rMap[catId] = c['given'];
                hasGiven = true;
              }
            }
          }
          if (hasGiven) {
            _selectedGroups[gId] = {
              'plan_group_id': gId,
              'rates': rMap,
              'symbol_rates': <String, dynamic>{},
              'blocked': <dynamic>[],
              'expanded': true,
            };
          }
        }
      }
    } else if (payload['template'] is Map &&
        payload['template']['caps'] is List) {
      _availableCaps = List.from(payload['template']['caps']);
    } else if (payload['groups'] is List && _availableCaps.isEmpty) {
      _availableCaps = List.from(payload['groups']);
    }
  }

  Future<void> _submit() async {
    final name = _nameController.text.trim();
    if (name.isEmpty) {
      CustomToastService.showError(
        message: TranslationUtils.tr('ibm_please_enter_a_plan_name'),
      );
      _tabController.animateTo(0);
      return;
    }

    if (isPartnerPlanNameTaken(name, widget.existingPlanNames)) {
      CustomToastService.showError(
        message: TranslationUtils.tr('ibm_plan_name_taken'),
      );
      _tabController.animateTo(0);
      return;
    }

    if (_selectedGroups.isEmpty) {
      CustomToastService.showError(
        message: TranslationUtils.tr('ibm_please_add_at_least_one_group'),
      );
      return;
    }

    // Construct groups payload
    List<Map<String, dynamic>> groupsPayload = [];
    _selectedGroups.forEach((groupId, data) {
      final Map<String, dynamic> ratesMap = {};
      if (data['rates'] is Map) {
        (data['rates'] as Map).forEach((catId, rate) {
          ratesMap[catId.toString()] = double.tryParse(rate.toString()) ?? 0.0;
        });
      }

      final Map<String, dynamic> symRatesMap = {};
      if (data['symbol_rates'] is Map) {
        (data['symbol_rates'] as Map).forEach((symId, rate) {
          symRatesMap[symId.toString()] =
              double.tryParse(rate.toString()) ?? 0.0;
        });
      }

      // The server matches blocked symbols by name (same as the web portal);
      // numeric entries are symbol IDs loaded from an existing plan.
      final List<String> blockedSymbolNames = [];
      final List<int> blockedSymbolIds = [];
      if (data['blocked'] is List) {
        for (var item in data['blocked']) {
          final value = item.toString().trim();
          if (value.isEmpty) continue;
          final id = int.tryParse(value);
          if (id != null) {
            blockedSymbolIds.add(id);
          } else {
            blockedSymbolNames.add(value.toUpperCase());
          }
        }
      }

      groupsPayload.add({
        'group_id': groupId,
        // Left out, the server would default it to true and unhide the group.
        if (data['show_to_downline'] is bool)
          'show_to_downline': data['show_to_downline'],
        'rates': ratesMap,
        'symbol_rates': symRatesMap,
        'blocked_symbol_names': blockedSymbolNames,
        if (blockedSymbolIds.isNotEmpty) 'blocked_symbol_ids': blockedSymbolIds,
      });
    });

    final payload = {
      'plan_name': name,
      'description': _descController.text.trim(),
      'is_active': _isActive,
      'groups': groupsPayload,
    };

    setState(() {
      _isSubmitting = true;
    });

    try {
      final res =
          widget.planId == null
              ? await IbmApiProvider().createPartnerPlan(payload)
              : await IbmApiProvider().updatePartnerPlan(
                widget.planId!,
                payload,
              );

      if (res.success) {
        CustomToastService.showSuccess(
          message:
              widget.planId == null
                  ? TranslationUtils.tr('ibm_plan_created_successfully')
                  : TranslationUtils.tr('ibm_plan_updated_successfully'),
        );
        if (Get.isRegistered<IbmController>()) {
          Get.find<IbmController>().fetchPlans();
          Get.find<IbmController>().fetchMyPlan();
        }
        Get.back(result: true);
      } else {
        CustomToastService.showError(
          message:
              res.message ?? TranslationUtils.tr('ibm_failed_to_save_plan'),
        );
      }
    } catch (e) {
      debugPrint('Error saving partner plan: $e');
      CustomToastService.showError(
        message: TranslationUtils.tr('ibm_failed_to_save_plan'),
      );
    } finally {
      if (mounted) {
        setState(() {
          _isSubmitting = false;
        });
      }
    }
  }

  @override
  void dispose() {
    _tabController.dispose();
    for (final controller in _rateControllers.values) {
      controller.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final barColor =
        AppColors.isDarkMode ? AppColors.pureBlack : AppColors.whiteColor;
    final isLastStep = _tabController.index == 1;

    return Scaffold(
      backgroundColor: AppColors.tradeBackground,
      appBar: AppBar(
        title: Text(
          widget.readOnly
              ? TranslationUtils.tr('ibm_view_partner_plan')
              : (widget.planId == null
                  ? TranslationUtils.tr('ibm_create_partner_plan')
                  : TranslationUtils.tr('ibm_edit_partner_plan')),
          style: TextStyle(
            color: AppColors.textPrimary,
            fontSize: 16.sp,
            fontWeight: FontWeight.w700,
          ),
        ),
        backgroundColor: barColor,
        elevation: 0,
        scrolledUnderElevation: 0,
        surfaceTintColor: Colors.transparent,
        iconTheme: IconThemeData(color: AppColors.textPrimary),
        bottom:
            widget.readOnly
                ? null
                : _StepTabs(controller: _tabController, background: barColor),
      ),
      body:
          _isLoading
              ? Center(
                child: CircularProgressIndicator(color: AppColors.primary),
              )
              : _error != null
              ? _LoadError(message: _error!, onRetry: _fetchData)
              : widget.readOnly
              ? _buildReadOnlyBody()
              : TabBarView(
                controller: _tabController,
                physics: const NeverScrollableScrollPhysics(),
                children: [_buildDetailsTab(), _buildGroupsRatesTab()],
              ),
      bottomNavigationBar:
          _isLoading || _error != null || widget.readOnly
              ? null
              : _BottomActions(
                background: barColor,
                isSubmitting: _isSubmitting,
                primaryLabel:
                    isLastStep
                        ? TranslationUtils.tr('ibm_save_plan')
                        : TranslationUtils.tr('ibm_next_groups_and_rates'),
                primaryIcon:
                    isLastStep
                        ? Icons.check_rounded
                        : Icons.arrow_forward_rounded,
                onCancel: () => Get.back(),
                onPrimary: () {
                  if (_tabController.index == 0) {
                    if (_formKey.currentState!.validate()) {
                      _tabController.animateTo(1);
                    }
                  } else {
                    _submit();
                  }
                },
              ),
    );
  }

  Widget _buildDetailsTab() {
    return SingleChildScrollView(
      padding: EdgeInsets.all(16.w),
      child: _SectionCard(child: _buildDetailsFields()),
    );
  }

  Widget _buildDetailsFields() {
    return Form(
      key: _formKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _FieldLabel(
            TranslationUtils.tr('copy_trading_create_plan_plan_name'),
          ),
          SizedBox(height: 6.h),
          TextFormField(
            controller: _nameController,
            readOnly: widget.readOnly,
            maxLength: widget.readOnly ? null : _maxPlanNameLength,
            style: TextStyle(fontSize: 14.sp, color: AppColors.textPrimary),
            decoration: _fieldDecoration(prefixIcon: Icons.sell_outlined),
            validator: (val) {
              if (val == null || val.trim().isEmpty) {
                return TranslationUtils.tr('ibm_required');
              }
              if (isPartnerPlanNameTaken(val, widget.existingPlanNames)) {
                return TranslationUtils.tr('ibm_plan_name_taken');
              }
              return null;
            },
          ),
          SizedBox(height: 10.h),
          _FieldLabel(TranslationUtils.tr('common_description')),
          SizedBox(height: 6.h),
          TextFormField(
            controller: _descController,
            maxLines: 3,
            readOnly: widget.readOnly,
            style: TextStyle(fontSize: 14.sp, color: AppColors.textPrimary),
            decoration: _fieldDecoration(),
          ),
          SizedBox(height: 16.h),
          _StatusTile(
            isActive: _isActive,
            onChanged:
                widget.readOnly
                    ? null
                    : (val) => setState(() => _isActive = val),
          ),
        ],
      ),
    );
  }

  Widget _buildReadOnlyBody() {
    return SingleChildScrollView(
      padding: EdgeInsets.only(bottom: 24.h),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: EdgeInsets.fromLTRB(16.w, 16.h, 16.w, 0),
            child: _SectionCard(child: _buildDetailsFields()),
          ),
          const _InfoBanner(),
          if (_availableCaps.isEmpty)
            const Center(child: _EmptyGroups())
          else
            ...List.generate(_availableCaps.length, (index) {
              final cap = _availableCaps[index];
              final int groupId = cap['group_id'] ?? cap['id'] ?? 0;
              final String groupName =
                  cap['group_name'] ??
                  cap['name'] ??
                  TranslationUtils.trArgs('ibm_group_numbered', {
                    'number': '$groupId',
                  });
              final bool isAdded = _selectedGroups.containsKey(groupId);
              return _buildGroupRow(groupId, groupName, cap, isAdded);
            }),
        ],
      ),
    );
  }

  Widget _buildGroupsRatesTab() {
    return Column(
      children: [
        const _InfoBanner(),
        Expanded(
          child:
              _availableCaps.isEmpty
                  ? const Center(child: _EmptyGroups())
                  : ListView.builder(
                    padding: EdgeInsets.only(bottom: 16.h),
                    itemCount: _availableCaps.length,
                    itemBuilder: (context, index) {
                      final cap = _availableCaps[index];
                      final int groupId = cap['group_id'] ?? cap['id'] ?? 0;
                      final String groupName =
                          cap['group_name'] ??
                          cap['name'] ??
                          TranslationUtils.trArgs('ibm_group_numbered', {
                            'number': '$groupId',
                          });
                      final bool isAdded = _selectedGroups.containsKey(groupId);

                      return _buildGroupRow(groupId, groupName, cap, isAdded);
                    },
                  ),
        ),
      ],
    );
  }

  Widget _buildGroupRow(
    int groupId,
    String groupName,
    dynamic cap,
    bool isAdded,
  ) {
    final bool isExpanded =
        isAdded && _selectedGroups[groupId]!['expanded'] == true;
    void toggle() =>
        setState(() => _selectedGroups[groupId]!['expanded'] = !isExpanded);

    return AnimatedContainer(
      duration: const Duration(milliseconds: 200),
      margin: EdgeInsets.symmetric(horizontal: 16.w, vertical: 5.h),
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: AppColors.card,
        borderRadius: BorderRadius.circular(14.r),
        border: Border.all(
          color:
              isAdded
                  ? AppColors.primary.withValues(alpha: 0.4)
                  : AppColors.divider.withValues(alpha: 0.7),
        ),
        boxShadow:
            isExpanded
                ? [
                  BoxShadow(
                    color: AppColors.shadow,
                    blurRadius: 14,
                    offset: const Offset(0, 4),
                  ),
                ]
                : null,
      ),
      child: Material(
        type: MaterialType.transparency,
        child: Column(
          children: [
            InkWell(
              onTap: isAdded ? toggle : null,
              child: Padding(
                padding: EdgeInsetsDirectional.fromSTEB(12.w, 10.h, 10.w, 10.h),
                child: Row(
                  children: [
                    _GroupBadge(isAdded: isAdded),
                    SizedBox(width: 10.w),
                    Expanded(
                      child: Text(
                        groupName,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 14.sp,
                          color: AppColors.textPrimary,
                        ),
                      ),
                    ),
                    if (isAdded) ...[
                      _PillButton(
                        label:
                            isExpanded
                                ? TranslationUtils.tr('bank_list_close')
                                : TranslationUtils.tr('ibm_set_rates'),
                        color: AppColors.primary,
                        icon: AnimatedRotation(
                          turns: isExpanded ? 0.5 : 0,
                          duration: const Duration(milliseconds: 200),
                          child: Icon(
                            Icons.keyboard_arrow_down_rounded,
                            size: 16.w,
                            color: AppColors.primary,
                          ),
                        ),
                        onTap: toggle,
                      ),
                      if (!widget.readOnly) ...[
                        SizedBox(width: 6.w),
                        _PillButton(
                          label: TranslationUtils.tr('general_remove'),
                          color: AppColors.statusRed,
                          icon: Icon(
                            Icons.close_rounded,
                            size: 14.w,
                            color: AppColors.statusRed,
                          ),
                          onTap: () {
                            // Re-adding the group starts with empty boxes.
                            for (final entry in _rateControllers.entries) {
                              if (entry.key.startsWith('$groupId|')) {
                                entry.value.clear();
                              }
                            }
                            setState(() {
                              _selectedGroups.remove(groupId);
                            });
                          },
                        ),
                      ],
                    ] else if (!widget.readOnly)
                      _PillButton(
                        label: TranslationUtils.tr('account_management_add'),
                        color: AppColors.primary,
                        icon: Icon(
                          Icons.add_rounded,
                          size: 14.w,
                          color: AppColors.primary,
                        ),
                        onTap: () {
                          setState(() {
                            _selectedGroups[groupId] = {
                              'rates': <String, dynamic>{},
                              'symbol_rates': <String, dynamic>{},
                              'blocked': <dynamic>[],
                              'expanded': true,
                            };
                          });
                        },
                      ),
                  ],
                ),
              ),
            ),
            AnimatedSize(
              duration: const Duration(milliseconds: 220),
              curve: Curves.easeOutCubic,
              alignment: Alignment.topCenter,
              child:
                  isExpanded
                      ? _buildRatesForm(groupId, cap)
                      : const SizedBox(width: double.infinity),
            ),
          ],
        ),
      ),
    );
  }

  final Map<int, TextEditingController> _blockSymbolControllers = {};

  // Keyed by _rateKey so "Copy to all" can update rows other than the one tapped.
  final Map<String, TextEditingController> _rateControllers = {};

  String _rateKey(int groupId, String table, String id) =>
      '$groupId|$table|$id';

  TextEditingController _rateController(
    int groupId,
    String table,
    String id,
    double rate,
  ) {
    return _rateControllers.putIfAbsent(
      _rateKey(groupId, table, id),
      () => TextEditingController(
        text:
            rate > 0
                ? (rate % 1 == 0 ? rate.toInt().toString() : rate.toString())
                : '',
      ),
    );
  }

  /// Puts the first row's rate into every other row of the same table and
  /// group, as typed: rows above their cap show "Max" and the server refuses them.
  void _copyFirstRateToAll(int groupId, String table, List<String> ids) {
    final text =
        _rateControllers[_rateKey(groupId, table, ids.first)]?.text.trim() ??
        '';
    final rate = double.tryParse(text);
    if (rate == null) return;
    setState(() {
      for (final id in ids.skip(1)) {
        _rateControllers[_rateKey(groupId, table, id)]?.text = text;
        _selectedGroups[groupId]![table][id] = rate;
      }
    });
  }

  Widget _buildRatesForm(int groupId, dynamic cap) {
    // Attempt to extract categories / instruments
    List<dynamic> categories = cap['categories'] ?? cap['rates'] ?? [];
    List<dynamic> symbolRates = cap['symbol_rates'] ?? [];
    List<dynamic> blockedSymbols = _selectedGroups[groupId]!['blocked'] ?? [];
    final categoryIds = [
      for (final cat in categories)
        (cat['symbol_category_id'] ?? cat['id'] ?? cat['category_id'] ?? '')
            .toString(),
    ];
    final symbolIds = [
      for (final sym in symbolRates)
        (sym['symbol_id'] ?? sym['id'] ?? '').toString(),
    ];

    if (!_blockSymbolControllers.containsKey(groupId)) {
      _blockSymbolControllers[groupId] = TextEditingController();
    }
    final blockController = _blockSymbolControllers[groupId]!;

    return Padding(
      padding: EdgeInsets.fromLTRB(12.w, 0, 12.w, 14.h),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Divider(height: 1, color: AppColors.divider.withValues(alpha: 0.7)),
          SizedBox(height: 12.h),
          _SectionTitle(
            icon: Icons.category_outlined,
            text: TranslationUtils.tr('ibm_rebate_per_instrument_type'),
          ),
          SizedBox(height: 8.h),
          _RateTableHeader(firstLabel: TranslationUtils.tr('ibm_instrument')),

          if (categories.isEmpty)
            Padding(
              padding: EdgeInsets.symmetric(horizontal: 10.w, vertical: 10.h),
              child: Text(
                TranslationUtils.tr('ibm_no_instrument_categories_found'),
                style: TextStyle(
                  color: AppColors.textSecondary,
                  fontSize: 12.sp,
                ),
              ),
            )
          else
            ...categories.asMap().entries.map((entry) {
              final cat = entry.value;
              final String catId = categoryIds[entry.key];
              final String name =
                  cat['category'] ??
                  cat['name'] ??
                  cat['category_name'] ??
                  TranslationUtils.trArgs('ibm_category_numbered', {
                    'number': '$catId',
                  });
              final double parentCap =
                  double.tryParse(
                    cat['max_allowed']?.toString() ??
                        cat['max_rate']?.toString() ??
                        '0',
                  ) ??
                  0;

              // Get current set rate
              double currentRate =
                  double.tryParse(
                    _selectedGroups[groupId]!['rates'][catId]?.toString() ??
                        cat['given']?.toString() ??
                        '0',
                  ) ??
                  0;
              final controller = _rateController(
                groupId,
                'rates',
                catId,
                currentRate,
              );

              return _RateRow(
                name: name,
                parentCap: parentCap,
                rate: currentRate,
                controller: controller,
                readOnly: widget.readOnly,
                onChanged: (val) {
                  _selectedGroups[groupId]!['rates'][catId] =
                      double.tryParse(val) ?? 0;
                  setState(() {});
                },
                showCopyToAll:
                    entry.key == 0 && !widget.readOnly && categories.length > 1,
                onCopyToAll:
                    double.tryParse(controller.text.trim()) == null
                        ? null
                        : () =>
                            _copyFirstRateToAll(groupId, 'rates', categoryIds),
              );
            }),

          if (symbolRates.isNotEmpty) ...[
            SizedBox(height: 16.h),
            _SectionTitle(
              icon: Icons.show_chart_rounded,
              text: TranslationUtils.tr('ibm_rebate_per_symbol'),
            ),
            SizedBox(height: 8.h),
            _RateTableHeader(firstLabel: TranslationUtils.tr('ibm_symbol')),
            ...symbolRates.asMap().entries.map((entry) {
              final sym = entry.value;
              final String symId = symbolIds[entry.key];
              final String name =
                  sym['name'] ??
                  sym['symbol_name'] ??
                  TranslationUtils.trArgs('ibm_symbol_numbered', {
                    'number': symId,
                  });
              final double parentCap =
                  double.tryParse(
                    sym['max_allowed']?.toString() ??
                        sym['max_rate']?.toString() ??
                        '0',
                  ) ??
                  0;

              // Get current set symbol rate
              double currentRate =
                  double.tryParse(
                    _selectedGroups[groupId]!['symbol_rates'][symId]
                            ?.toString() ??
                        sym['given']?.toString() ??
                        '0',
                  ) ??
                  0;
              final controller = _rateController(
                groupId,
                'symbol_rates',
                symId,
                currentRate,
              );

              return _RateRow(
                name: name,
                parentCap: parentCap,
                rate: currentRate,
                controller: controller,
                readOnly: widget.readOnly,
                onChanged: (val) {
                  _selectedGroups[groupId]!['symbol_rates'][symId] =
                      double.tryParse(val) ?? 0;
                  setState(() {});
                },
                showCopyToAll:
                    entry.key == 0 &&
                    !widget.readOnly &&
                    symbolRates.length > 1,
                onCopyToAll:
                    double.tryParse(controller.text.trim()) == null
                        ? null
                        : () => _copyFirstRateToAll(
                          groupId,
                          'symbol_rates',
                          symbolIds,
                        ),
              );
            }),
          ],

          SizedBox(height: 16.h),
          _SectionTitle(
            icon: Icons.block,
            text: TranslationUtils.tr('ibm_block_symbols'),
          ),
          SizedBox(height: 8.h),
          if (!widget.readOnly) ...[
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: blockController,
                    textCapitalization: TextCapitalization.characters,
                    textInputAction: TextInputAction.done,
                    style: TextStyle(
                      fontSize: 13.sp,
                      color: AppColors.textPrimary,
                    ),
                    onSubmitted:
                        (_) => _blockSymbol(
                          groupId,
                          blockedSymbols,
                          blockController,
                        ),
                    decoration: _fieldDecoration(
                      hintText: TranslationUtils.tr('ibm_symbol_name_hint'),
                      prefixIcon: Icons.search_rounded,
                    ),
                  ),
                ),
                SizedBox(width: 8.w),
                ElevatedButton.icon(
                  onPressed:
                      () => _blockSymbol(
                        groupId,
                        blockedSymbols,
                        blockController,
                      ),
                  icon: Icon(Icons.block, size: 14.w),
                  label: Text(
                    TranslationUtils.tr('ibm_block'),
                    style: TextStyle(
                      fontSize: 12.sp,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  style: ElevatedButton.styleFrom(
                    minimumSize: Size(0, 42.h),
                    elevation: 0,
                    backgroundColor: AppColors.primary,
                    foregroundColor: AppColors.onPrimary,
                    padding: EdgeInsets.symmetric(horizontal: 14.w),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10.r),
                    ),
                  ),
                ),
              ],
            ),
            SizedBox(height: 6.h),
            Text(
              TranslationUtils.tr('ibm_symbols_matched_by_name'),
              style: TextStyle(fontSize: 10.sp, color: AppColors.textSecondary),
            ),
          ],
          if (blockedSymbols.isNotEmpty) ...[
            SizedBox(height: 10.h),
            Wrap(
              spacing: 6.w,
              runSpacing: 6.h,
              children: [
                for (final sym in blockedSymbols)
                  _BlockedSymbolChip(
                    label: sym.toString(),
                    onRemove:
                        widget.readOnly
                            ? null
                            : () {
                              setState(() {
                                blockedSymbols.remove(sym);
                                _selectedGroups[groupId]!['blocked'] =
                                    blockedSymbols;
                              });
                            },
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  void _blockSymbol(
    int groupId,
    List<dynamic> blockedSymbols,
    TextEditingController controller,
  ) {
    final sym = controller.text.trim().toUpperCase();
    if (sym.isEmpty || blockedSymbols.contains(sym)) return;
    setState(() {
      blockedSymbols.add(sym);
      _selectedGroups[groupId]!['blocked'] = blockedSymbols;
      controller.clear();
    });
  }
}

InputDecoration _fieldDecoration({
  String? hintText,
  IconData? prefixIcon,
  bool dense = false,
}) {
  final radius = BorderRadius.circular(dense ? 8.r : 10.r);
  OutlineInputBorder outline(Color color, [double width = 1]) =>
      OutlineInputBorder(
        borderRadius: radius,
        borderSide: BorderSide(color: color, width: width),
      );

  return InputDecoration(
    hintText: hintText,
    hintStyle: TextStyle(fontSize: 12.sp, color: AppColors.hint),
    filled: true,
    fillColor: AppColors.textFieldBg,
    isDense: true,
    prefixIcon:
        prefixIcon == null
            ? null
            : Icon(prefixIcon, size: 16.w, color: AppColors.textSecondary),
    prefixIconConstraints: BoxConstraints(minWidth: 36.w, minHeight: 0),
    contentPadding:
        dense
            ? EdgeInsets.symmetric(horizontal: 6.w, vertical: 9.h)
            : EdgeInsets.symmetric(horizontal: 12.w, vertical: 12.h),
    counterStyle: TextStyle(fontSize: 10.sp, color: AppColors.textSecondary),
    errorStyle: TextStyle(fontSize: 10.sp),
    border: outline(AppColors.divider),
    enabledBorder: outline(AppColors.divider),
    focusedBorder: outline(AppColors.primary, 1.4),
    errorBorder: outline(AppColors.statusRed),
    focusedErrorBorder: outline(AppColors.statusRed, 1.4),
  );
}

class _StepTabs extends StatelessWidget implements PreferredSizeWidget {
  const _StepTabs({required this.controller, required this.background});

  final TabController controller;
  final Color background;

  @override
  Size get preferredSize => Size.fromHeight(50.h);

  @override
  Widget build(BuildContext context) {
    return Container(
      color: background,
      padding: EdgeInsets.fromLTRB(16.w, 4.h, 16.w, 10.h),
      child: Container(
        height: 36.h,
        padding: EdgeInsets.all(3.w),
        decoration: BoxDecoration(
          color: AppColors.primary.withValues(alpha: 0.08),
          borderRadius: BorderRadius.circular(12.r),
        ),
        child: TabBar(
          controller: controller,
          indicator: BoxDecoration(
            color: AppColors.primary,
            borderRadius: BorderRadius.circular(9.r),
            boxShadow: [
              BoxShadow(
                color: AppColors.primary.withValues(alpha: 0.25),
                blurRadius: 8,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          indicatorSize: TabBarIndicatorSize.tab,
          dividerColor: Colors.transparent,
          splashBorderRadius: BorderRadius.circular(9.r),
          labelColor: AppColors.onPrimary,
          unselectedLabelColor: AppColors.textGrey,
          labelStyle: TextStyle(fontSize: 12.sp, fontWeight: FontWeight.w700),
          unselectedLabelStyle: TextStyle(
            fontSize: 12.sp,
            fontWeight: FontWeight.w600,
          ),
          tabs: [
            Tab(text: TranslationUtils.tr('ibm_step_1_details')),
            Tab(text: TranslationUtils.tr('ibm_step_2_groups_rates')),
          ],
        ),
      ),
    );
  }
}

class _BottomActions extends StatelessWidget {
  const _BottomActions({
    required this.background,
    required this.isSubmitting,
    required this.primaryLabel,
    required this.primaryIcon,
    required this.onCancel,
    required this.onPrimary,
  });

  final Color background;
  final bool isSubmitting;
  final String primaryLabel;
  final IconData primaryIcon;
  final VoidCallback onCancel;
  final VoidCallback onPrimary;

  @override
  Widget build(BuildContext context) {
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(12.r),
    );

    return Container(
      padding: EdgeInsets.fromLTRB(16.w, 10.h, 16.w, 10.h),
      decoration: BoxDecoration(
        color: background,
        border: Border(
          top: BorderSide(color: AppColors.divider.withValues(alpha: 0.6)),
        ),
      ),
      child: SafeArea(
        top: false,
        child: Row(
          children: [
            Expanded(
              flex: 2,
              child: OutlinedButton(
                onPressed: onCancel,
                style: OutlinedButton.styleFrom(
                  minimumSize: Size(0, 44.h),
                  foregroundColor: AppColors.textPrimary,
                  side: BorderSide(color: AppColors.divider),
                  shape: shape,
                ),
                child: Text(
                  TranslationUtils.tr('account_management_cancel'),
                  style: TextStyle(
                    fontSize: 13.sp,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),
            SizedBox(width: 10.w),
            Expanded(
              flex: 3,
              child: ElevatedButton(
                onPressed: isSubmitting ? null : onPrimary,
                style: ElevatedButton.styleFrom(
                  minimumSize: Size(0, 44.h),
                  elevation: 0,
                  backgroundColor: AppColors.primary,
                  foregroundColor: AppColors.onPrimary,
                  disabledBackgroundColor: AppColors.primary.withValues(
                    alpha: 0.6,
                  ),
                  padding: EdgeInsets.symmetric(horizontal: 12.w),
                  shape: shape,
                ),
                child:
                    isSubmitting
                        ? SizedBox(
                          width: 18.w,
                          height: 18.w,
                          child: CircularProgressIndicator(
                            color: AppColors.onPrimary,
                            strokeWidth: 2,
                          ),
                        )
                        : Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Flexible(
                              child: Text(
                                primaryLabel,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 13.sp,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                            SizedBox(width: 6.w),
                            Icon(primaryIcon, size: 16.w),
                          ],
                        ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _LoadError extends StatelessWidget {
  const _LoadError({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: EdgeInsets.all(24.w),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 56.w,
              height: 56.w,
              decoration: BoxDecoration(
                color: AppColors.statusRed.withValues(alpha: 0.1),
                shape: BoxShape.circle,
              ),
              child: Icon(
                Icons.error_outline_rounded,
                size: 26.w,
                color: AppColors.statusRed,
              ),
            ),
            SizedBox(height: 12.h),
            Text(
              message,
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 13.sp, color: AppColors.textSecondary),
            ),
            SizedBox(height: 14.h),
            OutlinedButton.icon(
              onPressed: onRetry,
              icon: Icon(Icons.refresh_rounded, size: 16.w),
              label: Text(TranslationUtils.tr('ibm_retry')),
              style: OutlinedButton.styleFrom(
                minimumSize: Size(0, 38.h),
                foregroundColor: AppColors.primary,
                side: BorderSide(
                  color: AppColors.primary.withValues(alpha: 0.4),
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10.r),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SectionCard extends StatelessWidget {
  const _SectionCard({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: EdgeInsets.all(14.w),
      decoration: BoxDecoration(
        color: AppColors.card,
        borderRadius: BorderRadius.circular(14.r),
        border: Border.all(color: AppColors.divider.withValues(alpha: 0.6)),
      ),
      child: child,
    );
  }
}

class _FieldLabel extends StatelessWidget {
  const _FieldLabel(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      style: TextStyle(
        fontSize: 12.sp,
        fontWeight: FontWeight.w600,
        color: AppColors.tradeTextCenterColor,
      ),
    );
  }
}

class _StatusTile extends StatelessWidget {
  const _StatusTile({required this.isActive, this.onChanged});

  final bool isActive;

  /// Null in read-only mode.
  final ValueChanged<bool>? onChanged;

  @override
  Widget build(BuildContext context) {
    final tint = isActive ? AppColors.statusGreen : AppColors.statusGrey;

    return AnimatedContainer(
      duration: const Duration(milliseconds: 200),
      padding: EdgeInsetsDirectional.fromSTEB(12.w, 8.h, 6.w, 8.h),
      decoration: BoxDecoration(
        color: tint.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(12.r),
        border: Border.all(color: tint.withValues(alpha: 0.3)),
      ),
      child: Row(
        children: [
          Container(
            width: 32.w,
            height: 32.w,
            decoration: BoxDecoration(
              color: tint.withValues(alpha: 0.15),
              shape: BoxShape.circle,
            ),
            child: Icon(
              isActive
                  ? Icons.check_circle_rounded
                  : Icons.pause_circle_filled_rounded,
              size: 18.w,
              color: tint,
            ),
          ),
          SizedBox(width: 10.w),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  TranslationUtils.tr('common_status'),
                  style: TextStyle(
                    fontSize: 10.5.sp,
                    color: AppColors.textSecondary,
                  ),
                ),
                SizedBox(height: 2.h),
                Text(
                  isActive
                      ? TranslationUtils.tr('chart_active')
                      : TranslationUtils.tr('wallet_inactive'),
                  style: TextStyle(
                    fontSize: 13.5.sp,
                    fontWeight: FontWeight.w700,
                    color: AppColors.textPrimary,
                  ),
                ),
              ],
            ),
          ),
          Switch.adaptive(
            value: isActive,
            onChanged: onChanged,
            activeTrackColor: AppColors.statusGreen,
          ),
        ],
      ),
    );
  }
}

class _InfoBanner extends StatelessWidget {
  const _InfoBanner();

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: EdgeInsets.fromLTRB(16.w, 14.h, 16.w, 8.h),
      padding: EdgeInsets.all(12.w),
      decoration: BoxDecoration(
        color: AppColors.primary.withValues(alpha: 0.06),
        borderRadius: BorderRadius.circular(12.r),
        border: Border.all(color: AppColors.primary.withValues(alpha: 0.15)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            Icons.info_outline_rounded,
            size: 18.w,
            color: AppColors.primary,
          ),
          SizedBox(width: 10.w),
          Expanded(
            child: Text(
              TranslationUtils.tr('ibm_rates_shown_in_parent_cap'),
              style: TextStyle(
                fontSize: 11.5.sp,
                height: 1.35,
                color: AppColors.tradeTextCenterColor,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _EmptyGroups extends StatelessWidget {
  const _EmptyGroups();

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.all(24.w),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.layers_clear_outlined,
            size: 32.w,
            color: AppColors.textGreyLight,
          ),
          SizedBox(height: 8.h),
          Text(
            TranslationUtils.tr('ibm_no_groups_available'),
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 13.sp, color: AppColors.textSecondary),
          ),
        ],
      ),
    );
  }
}

class _GroupBadge extends StatelessWidget {
  const _GroupBadge({required this.isAdded});

  final bool isAdded;

  @override
  Widget build(BuildContext context) {
    return AnimatedContainer(
      duration: const Duration(milliseconds: 200),
      width: 30.w,
      height: 30.w,
      decoration: BoxDecoration(
        color: isAdded ? AppColors.primary : _mutedFill,
        borderRadius: BorderRadius.circular(9.r),
      ),
      child: Icon(
        isAdded ? Icons.check_rounded : Icons.layers_outlined,
        size: 16.w,
        color: isAdded ? AppColors.onPrimary : AppColors.textSecondary,
      ),
    );
  }
}

class _PillButton extends StatelessWidget {
  const _PillButton({
    required this.label,
    required this.icon,
    required this.color,
    required this.onTap,
  });

  final String label;
  final Widget icon;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: color.withValues(alpha: 0.1),
      shape: const StadiumBorder(),
      child: InkWell(
        customBorder: const StadiumBorder(),
        onTap: onTap,
        child: Padding(
          padding: EdgeInsets.symmetric(horizontal: 9.w, vertical: 5.h),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              icon,
              SizedBox(width: 3.w),
              Text(
                label,
                style: TextStyle(
                  fontSize: 11.sp,
                  fontWeight: FontWeight.w600,
                  color: color,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(icon, size: 14.w, color: AppColors.primary),
        SizedBox(width: 6.w),
        Expanded(
          child: Text(
            text.toUpperCase(),
            style: TextStyle(
              fontSize: 10.5.sp,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.4,
              color: AppColors.textSecondary,
            ),
          ),
        ),
      ],
    );
  }
}

class _RateTableHeader extends StatelessWidget {
  const _RateTableHeader({required this.firstLabel});

  final String firstLabel;

  @override
  Widget build(BuildContext context) {
    final style = TextStyle(
      fontSize: 9.5.sp,
      fontWeight: FontWeight.w700,
      letterSpacing: 0.3,
      color: AppColors.textSecondary,
    );
    Widget cell(String text, int flex, TextAlign align) => Expanded(
      flex: flex,
      child: Text(
        text.toUpperCase(),
        textAlign: align,
        maxLines: 2,
        style: style,
      ),
    );

    return Container(
      padding: EdgeInsets.symmetric(horizontal: 10.w, vertical: 7.h),
      decoration: BoxDecoration(
        color: _mutedFill,
        borderRadius: BorderRadius.circular(8.r),
      ),
      child: Row(
        children: [
          cell(firstLabel, 3, TextAlign.start),
          cell(TranslationUtils.tr('ibm_parent_cap'), 2, TextAlign.center),
          cell(TranslationUtils.tr('ibm_your_rate'), 3, TextAlign.center),
          cell(TranslationUtils.tr('ibm_you_keep'), 2, TextAlign.end),
        ],
      ),
    );
  }
}

class _BlockedSymbolChip extends StatelessWidget {
  const _BlockedSymbolChip({required this.label, this.onRemove});

  final String label;

  /// Null in read-only mode, which hides the remove icon.
  final VoidCallback? onRemove;

  @override
  Widget build(BuildContext context) {
    const tint = AppColors.statusRed;

    return Container(
      padding: EdgeInsetsDirectional.fromSTEB(
        10.w,
        5.h,
        onRemove == null ? 10.w : 4.w,
        5.h,
      ),
      decoration: BoxDecoration(
        color: tint.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(20.r),
        border: Border.all(color: tint.withValues(alpha: 0.3)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.block, size: 12.w, color: tint),
          SizedBox(width: 4.w),
          Text(
            label,
            style: TextStyle(
              fontSize: 11.sp,
              fontWeight: FontWeight.w600,
              color: tint,
            ),
          ),
          if (onRemove != null) ...[
            SizedBox(width: 2.w),
            InkWell(
              onTap: onRemove,
              customBorder: const CircleBorder(),
              child: Padding(
                padding: EdgeInsets.all(2.w),
                child: Icon(Icons.close_rounded, size: 14.w, color: tint),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// One row of a rebate table: name, parent cap, rate box and what the IB keeps.
class _RateRow extends StatelessWidget {
  const _RateRow({
    required this.name,
    required this.parentCap,
    required this.rate,
    required this.controller,
    required this.readOnly,
    required this.onChanged,
    this.showCopyToAll = false,
    this.onCopyToAll,
  });

  final String name;
  final double parentCap;
  final double rate;
  final TextEditingController controller;
  final bool readOnly;
  final ValueChanged<String> onChanged;
  final bool showCopyToAll;

  /// Null keeps the button greyed out (first box empty or not a number).
  final VoidCallback? onCopyToAll;

  @override
  Widget build(BuildContext context) {
    final youKeep = (parentCap - rate).clamp(0.0, 999999.0);
    final overCap = rate > parentCap;

    return Container(
      padding: EdgeInsets.symmetric(horizontal: 10.w, vertical: 7.h),
      decoration: BoxDecoration(
        border: Border(
          bottom: BorderSide(color: AppColors.divider.withValues(alpha: 0.5)),
        ),
      ),
      child: Column(
        children: [
          Row(
            children: [
              Expanded(
                flex: 3,
                child: Text(
                  name,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12.5.sp,
                    fontWeight: FontWeight.w600,
                    color: AppColors.textPrimary,
                  ),
                ),
              ),
              Expanded(
                flex: 2,
                child: Text(
                  '\$${parentCap.toStringAsFixed(2)}',
                  style: TextStyle(
                    color: AppColors.textSecondary,
                    fontSize: 12.sp,
                  ),
                  textAlign: TextAlign.center,
                ),
              ),
              Expanded(
                flex: 3,
                child: Padding(
                  padding: EdgeInsets.symmetric(horizontal: 6.w),
                  child: TextFormField(
                    controller: controller,
                    readOnly: readOnly,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 13.sp,
                      fontWeight: FontWeight.w600,
                      color: AppColors.textPrimary,
                    ),
                    decoration: _fieldDecoration(
                      hintText: '0.00',
                      dense: true,
                    ).copyWith(
                      errorText:
                          overCap
                              ? TranslationUtils.trArgs('ibm_rate_max', {
                                'max': '\$${parentCap.toStringAsFixed(2)}',
                              })
                              : null,
                    ),
                    onChanged: onChanged,
                  ),
                ),
              ),
              Expanded(
                flex: 2,
                child: Text(
                  '\$${youKeep.toStringAsFixed(2)}',
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 12.5.sp,
                    color:
                        overCap ? AppColors.textSecondary : AppColors.primary,
                  ),
                  textAlign: TextAlign.end,
                ),
              ),
            ],
          ),
          if (showCopyToAll)
            Padding(
              padding: EdgeInsets.only(top: 6.h),
              child: Row(
                children: [
                  // Lines the button up under the rate box (name 3 + cap 2).
                  const Spacer(flex: 5),
                  Expanded(
                    flex: 3,
                    child: Center(
                      child: TextButton.icon(
                        onPressed: onCopyToAll,
                        style: TextButton.styleFrom(
                          minimumSize: Size.zero,
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          padding: EdgeInsets.symmetric(
                            horizontal: 8.w,
                            vertical: 4.h,
                          ),
                          foregroundColor: AppColors.primary,
                          backgroundColor: AppColors.primary.withValues(
                            alpha: 0.08,
                          ),
                          disabledForegroundColor: AppColors.textGreyLight,
                          disabledBackgroundColor: _mutedFill,
                          shape: const StadiumBorder(),
                        ),
                        icon: Icon(Icons.copy_all_rounded, size: 13.w),
                        label: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            TranslationUtils.tr('ibm_copy_to_all'),
                            style: TextStyle(
                              fontSize: 10.5.sp,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                  const Spacer(flex: 2),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
