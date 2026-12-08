import 'dart:io';
import 'package:crm_app/brands/brand_resolver.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:country_picker/country_picker.dart';
import 'package:crm_app/constants/color.dart';
import 'package:crm_app/constants/text_styles.dart';
import 'package:crm_app/widgets/common_loading_widget.dart';
import 'package:crm_app/services/language_service.dart';
import 'package:crm_app/widgets/custom_toast.dart';
import 'package:crm_app/models/dropdown_models.dart';
import 'package:crm_app/screens/kyc/data/models/kyc_document_config.dart';
import 'package:crm_app/screens/kyc/view_models/compliance_controller.dart';
import 'package:crm_app/screens/kyc/presentation/widgets/kyc_colors.dart';
import 'package:crm_app/screens/kyc/presentation/widgets/shufti_verification_panel.dart';
import 'package:crm_app/screens/auth/view_models/auth_controller.dart';
import 'package:crm_app/services/app_settings_service.dart';

class UnifiedComplianceWizard extends StatefulWidget {
  const UnifiedComplianceWizard({Key? key}) : super(key: key);

  @override
  State<UnifiedComplianceWizard> createState() =>
      _UnifiedComplianceWizardState();
}

class _UnifiedComplianceWizardState extends State<UnifiedComplianceWizard> {
  late final ComplianceController controller;
  late final LanguageService languageService;
  final _formKey = GlobalKey<FormState>();

  String _selectedCountryCode = "+971";
  String _selectedCountryFlag = "🇦🇪";

  @override
  void initState() {
    super.initState();
    controller = Get.put(ComplianceController());
    languageService = Get.find<LanguageService>();
  }

  bool get _isComplianceForced {
    try {
      final auth = Get.find<AuthController>();
      return auth.profileData?.data.user.forceRegulatedForm == 1;
    } catch (_) {
      return false;
    }
  }

  bool get _isShufti => controller.documentConfig.value?.isShufti ?? false;

  KycColors get _c => KycColors.of(context);

  bool get _isKycMandatory =>
      Get.isRegistered<AppSettingsService>() &&
      Get.find<AppSettingsService>().current.forceKycBeforeAccess;

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      child: Obx(() {
        final step = controller.currentStep.value;
        return Scaffold(
          backgroundColor: _c.scaffold,
          appBar: AppBar(
            backgroundColor: _c.card,
            surfaceTintColor: Colors.transparent,
            elevation: 0,
            scrolledUnderElevation: 0,
            automaticallyImplyLeading: false,
            centerTitle: true,
            title: Text(
              TranslationUtils.tr('kyc_verification'),
              style: AppTextStyles.bodyText.copyWith(
                color: _c.textPrimary,
                fontSize: 16.sp,
                fontWeight: FontWeight.w700,
                letterSpacing: 0.3,
              ),
            ),
            actions: [
              IconButton(
                icon: Container(
                  width: 24.w,
                  height: 24.h,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(color: _c.textPrimary.withOpacity(0.6)),
                  ),
                  child: Icon(Icons.close, size: 14.w, color: _c.textPrimary),
                ),
                onPressed: _showExitConfirmation,
              ),
              SizedBox(width: 12.w),
            ],
          ),
          body: SafeArea(
            bottom: false,
            child: Column(
              children: [
                _buildStepper(),
                Expanded(
                  child:
                      controller.isSchemaLoading.value ||
                              controller.isResolvingStep.value
                          ? Center(
                            child: CommonLoadingWidget(
                              message: TranslationUtils.tr(
                                'unified_compliance_wizard_loading_details',
                              ),
                              size: 40.0,
                              color: _c.primary,
                            ),
                          )
                          : step == 1 && _isShufti
                          // The web page scrolls itself, so no scroll view.
                          ? Padding(
                            padding: EdgeInsets.fromLTRB(16.w, 12.h, 16.w, 8.h),
                            child: ShuftiVerificationPanel(
                              controller: controller,
                            ),
                          )
                          : SingleChildScrollView(
                            padding: EdgeInsets.symmetric(
                              horizontal: 16.w,
                              vertical: 16.h,
                            ),
                            child: _buildCurrentStepChild(step),
                          ),
                ),
              ],
            ),
          ),
          bottomNavigationBar:
              controller.isResolvingStep.value
                  ? null
                  : _buildBottomActionBar(step),
        );
      }),
    );
  }

  // --- Exit Confirmation Dialog ---
  /// Back to the screen that opened the wizard (Settings, deposit, withdraw
  /// ...); after login it is the only route, so go to the dashboard.
  void _leaveWizard() {
    final navigator = Navigator.of(context);
    if (navigator.canPop()) {
      navigator.pop();
    } else {
      Get.offAllNamed('/trading');
    }
  }

  void _showExitConfirmation() {
    Get.dialog(
      ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: MediaQuery.of(context).size.width * 0.9,
          maxHeight: MediaQuery.of(context).size.height * 0.6,
        ),
        child: AlertDialog(
          backgroundColor: _c.card,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
          ),
          title: Column(
            children: [
              Align(
                alignment: AlignmentDirectional.topEnd,
                child: GestureDetector(
                  onTap: () {
                    Navigator.of(context).pop();
                  },
                  child: Container(
                    width: 24.w,
                    height: 24.h,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(color: _c.icongrey),
                    ),
                    child: Icon(Icons.close, size: 14.w, color: _c.icongrey),
                  ),
                ),
              ),
              SvgPicture.asset(
                'assets/svg/kyc/personalcard.svg',
                height: 60.h,
                width: 60.w,
                color: _c.primary,
              ),
              SizedBox(height: 16.h),
              Text(
                TranslationUtils.tr('unified_compliance_wizard_verify_later'),
                style: AppTextStyles.bodyText.copyWith(
                  fontSize: 16.sp,
                  fontWeight: FontWeight.w600,
                  color: _c.textPrimary,
                ),
              ),
            ],
          ),
          content: Text(
            TranslationUtils.tr(
              'unified_compliance_wizard_you_can_continue_later_but_you',
            ),
            style: AppTextStyles.bodyText.copyWith(
              fontSize: 14.sp,
              height: 1.57,
              color: _c.textGrey,
            ),
            textAlign: TextAlign.center,
          ),
          actions: [
            Row(
              children: [
                if (controller.currentStep.value > 0 ||
                    !(Get.find<BrandResolver>().activeBrand.value.value ==
                            'riyadex' &&
                        _isComplianceForced)) ...[
                  Expanded(
                    child: TextButton(
                      onPressed: () {
                        Navigator.of(context).pop(); // the dialog
                        // Mandatory KYC: the dashboard is locked, so reopen the pending step.
                        if (_isKycMandatory) {
                          controller.resolvePendingStep();
                          return;
                        }
                        _leaveWizard();
                      },
                      style: TextButton.styleFrom(
                        backgroundColor: _c.primary.withAlpha(20),
                        foregroundColor: _c.primary,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                        padding: EdgeInsets.symmetric(vertical: 12.h),
                      ),
                      child: Text(
                        TranslationUtils.tr(
                          'unified_compliance_wizard_verify_later_button',
                        ),
                        style: AppTextStyles.bodyText.copyWith(
                          fontSize: 13.sp,
                          fontWeight: FontWeight.w700,
                        ),
                        textAlign: TextAlign.center,
                      ),
                    ),
                  ),
                  SizedBox(width: 12.w),
                ],
                Expanded(
                  child: ElevatedButton(
                    onPressed: () {
                      Navigator.of(context).pop();
                    },
                    style: ElevatedButton.styleFrom(
                      backgroundColor: _c.primary,
                      foregroundColor: _c.onPrimary,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                      padding: EdgeInsets.symmetric(vertical: 12.h),
                      elevation: 0,
                    ),
                    child: Text(
                      TranslationUtils.tr('account_created_continue'),
                      style: AppTextStyles.bodyText.copyWith(
                        fontSize: 13.sp,
                        fontWeight: FontWeight.w700,
                        color: _c.onPrimary,
                      ),
                      textAlign: TextAlign.center,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  // Resolves child widget based on step
  Widget _buildCurrentStepChild(int step) {
    try {
      switch (step) {
        case 0:
          return _buildStep1ProfileAndCompliance();
        case 1:
          return _buildStep2Documents();
        case 2:
          return _buildStep3Review();
        default:
          return _buildStep4Complete();
      }
    } catch (e, stack) {
      return Container(
        padding: EdgeInsets.all(16.w),
        margin: EdgeInsets.all(16.w),
        decoration: BoxDecoration(
          color: AppColors.error.withValues(alpha: 0.1),
          borderRadius: BorderRadius.circular(12.r),
          border: Border.all(color: AppColors.error),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Rendering Error (Step $step):',
              style: AppTextStyles.bodyText.copyWith(
                color: AppColors.error,
                fontWeight: FontWeight.bold,
                fontSize: 14.sp,
              ),
            ),
            SizedBox(height: 8.h),
            Text(
              e.toString(),
              style: AppTextStyles.bodyText.copyWith(
                color: AppColors.error,
                fontWeight: FontWeight.w600,
                fontSize: 12.sp,
              ),
            ),
            SizedBox(height: 8.h),
            Text(
              stack.toString(),
              style: AppTextStyles.bodyText.copyWith(
                color: AppColors.error.withValues(alpha: 0.7),
                fontSize: 10.sp,
              ),
            ),
          ],
        ),
      );
    }
  }

  // --- UI Stepper Header ---
  Widget _buildStepper() {
    final step = controller.currentStep.value;
    final statuses = controller.stepStatuses;
    return Container(
      padding: EdgeInsets.symmetric(vertical: 14.h, horizontal: 16.w),
      decoration: BoxDecoration(
        color: _c.card,
        border: Border(bottom: BorderSide(color: _c.border, width: 0.5)),
        boxShadow: [
          BoxShadow(
            color: _c.shadow,
            blurRadius: 4,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              _buildStepNode(
                0,
                '1',
                TranslationUtils.tr('global_drawer_profile'),
                step >= 0,
                statuses[0],
              ),
              _buildStepLine(step >= 1),
              _buildStepNode(
                1,
                '2',
                TranslationUtils.tr('unified_compliance_wizard_documents'),
                step >= 1,
                statuses[1],
              ),
              _buildStepLine(step >= 2),
              _buildStepNode(
                2,
                '3',
                TranslationUtils.tr('unified_compliance_wizard_review'),
                step >= 2,
                statuses[2],
              ),
              _buildStepLine(step >= 3),
              _buildStepNode(
                3,
                '4',
                TranslationUtils.tr('unified_compliance_wizard_complete'),
                step >= 3,
                statuses[3],
              ),
            ],
          ),
          SizedBox(height: 12.h),
          Text(
            step == 0
                ? TranslationUtils.tr(
                  'unified_compliance_wizard_complete_your_profile',
                )
                : step == 1
                ? TranslationUtils.tr(
                  _isShufti ? 'kyc_shufti_title' : 'kyc_upload_documents',
                )
                : step == 2
                ? TranslationUtils.tr(
                  'unified_compliance_wizard_review_and_submit',
                )
                : TranslationUtils.tr(
                  'unified_compliance_wizard_verification_submitted',
                ),
            style: AppTextStyles.bodyText.copyWith(
              fontSize: 15.sp,
              fontWeight: FontWeight.w800,
              color: _c.textPrimary,
            ),
          ),
          SizedBox(height: 2.h),
          Text(
            step == 0
                ? TranslationUtils.tr(
                  'unified_compliance_wizard_please_provide_your_personal_details_to',
                )
                : step == 1
                ? TranslationUtils.tr(
                  _isShufti
                      ? 'kyc_shufti_subtitle'
                      : 'unified_compliance_wizard_please_upload_front_and_back_pictures',
                )
                : step == 2
                ? TranslationUtils.tr(
                  'unified_compliance_wizard_confirm_details_before_finishing',
                )
                : TranslationUtils.tr(
                  'unified_compliance_wizard_your_details_have_been_successfully_saved',
                ),
            style: AppTextStyles.bodyText.copyWith(
              fontSize: 11.sp,
              color: _c.textGrey,
              fontWeight: FontWeight.w500,
            ),
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }

  Widget _buildStepNode(
    int index,
    String num,
    String label,
    bool isActive,
    KycStepStatus status,
  ) {
    final isCurrent = controller.currentStep.value == index;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        AnimatedContainer(
          duration: const Duration(milliseconds: 300),
          width: 32.w,
          height: 32.h,
          decoration: BoxDecoration(
            color:
                isCurrent
                    ? _c.primary
                    : isActive
                    ? _c.primary.withOpacity(0.12)
                    : _c.surface,
            shape: BoxShape.circle,
            boxShadow:
                isCurrent
                    ? [
                      BoxShadow(
                        color: _c.primary.withOpacity(0.3),
                        blurRadius: 8,
                        offset: const Offset(0, 3),
                      ),
                    ]
                    : null,
            border: Border.all(
              color:
                  isCurrent
                      ? _c.primary
                      : isActive
                      ? _c.primary.withOpacity(0.4)
                      : _c.border,
              width: 1.5,
            ),
          ),
          child: Center(
            child: Text(
              num,
              style: AppTextStyles.bodyText.copyWith(
                fontSize: 13.sp,
                fontWeight: FontWeight.w800,
                color:
                    isCurrent
                        ? _c.onPrimary
                        : isActive
                        ? _c.primary
                        : _c.textGrey,
              ),
            ),
          ),
        ),
        SizedBox(height: 4.h),
        Text(
          label,
          style: AppTextStyles.bodyText.copyWith(
            fontSize: 10.sp,
            fontWeight: isCurrent ? FontWeight.w700 : FontWeight.w500,
            color: isCurrent ? _c.primary : _c.textGrey,
          ),
        ),
        _StepStatusLabel(status: status),
      ],
    );
  }

  Widget _buildStepLine(bool isDone) {
    return Expanded(
      child: Padding(
        padding: EdgeInsetsDirectional.only(start: 4.w, end: 4.w, bottom: 28.h),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 300),
          height: 2.h,
          decoration: BoxDecoration(
            color: isDone ? _c.primary : _c.border,
            borderRadius: BorderRadius.circular(1.r),
          ),
        ),
      ),
    );
  }

  // --- Step 1 Layout (Profile Info + Residential Address + Compliance Form) ---
  Widget _buildStep1ProfileAndCompliance() {
    return Form(
      key: _formKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Profile loaded banner
          Container(
            padding: EdgeInsets.symmetric(horizontal: 12.w, vertical: 10.h),
            decoration: BoxDecoration(
              color: _c.primary.withValues(alpha: 0.06),
              borderRadius: BorderRadius.circular(10.r),
              border: Border.all(color: _c.primary.withValues(alpha: 0.2)),
            ),
            child: Row(
              children: [
                Icon(
                  Icons.verified_user_rounded,
                  color: _c.primary,
                  size: 18.w,
                ),
                SizedBox(width: 8.w),
                Expanded(
                  child: Text(
                    TranslationUtils.tr(
                      'unified_compliance_wizard_profile_details_loaded_dynamically_from_client',
                    ),
                    style: AppTextStyles.bodyText.copyWith(
                      fontSize: 11.5.sp,
                      color: _c.textPrimary,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
          ),
          SizedBox(height: 20.h),

          // Card 1: Basic Profile Information
          _buildPremiumSectionCard(
            title: TranslationUtils.tr(
              'unified_compliance_wizard_basic_profile_information',
            ),
            icon: Icons.person_pin_rounded,
            children: [
              _buildFormInput(
                'email',
                TranslationUtils.tr('tw_email'),
                isRequired: true,
                readOnly: true,
                prefixIcon: Icons.email_outlined,
              ),
              SizedBox(height: 14.h),
              _buildFormInput(
                'mobile',
                TranslationUtils.tr('edit_profile_mobile_number'),
                isRequired: true,
                readOnly: true,
                isPhone: true,
                prefixIcon: Icons.phone_android_outlined,
              ),
              SizedBox(height: 14.h),
              _buildFormInput(
                'first_name',
                TranslationUtils.tr('create_account_screen_first_name'),
                isRequired: true,
                prefixIcon: Icons.badge_outlined,
              ),
              SizedBox(height: 14.h),
              _buildFormInput(
                'last_name',
                TranslationUtils.tr('create_account_screen_last_name'),
                isRequired: true,
                prefixIcon: Icons.badge_outlined,
              ),
              SizedBox(height: 14.h),
              _buildOptionsDropdownField(
                label: TranslationUtils.tr(
                  'unified_compliance_wizard_title_selector',
                ),
                fieldKey: 'title',
                options: [
                  {'value': 'Mr', 'label': 'Mr'},
                  {
                    'value': 'Mrs',
                    'label': TranslationUtils.tr(
                      'unified_compliance_wizard_mrs',
                    ),
                  },
                  {'value': 'Ms', 'label': 'Ms'},
                  {'value': 'Dr', 'label': 'Dr'},
                ],
              ),
              SizedBox(height: 14.h),
              _buildOptionsDropdownField(
                label: TranslationUtils.tr(
                  'unified_compliance_wizard_gender_selector',
                ),
                fieldKey: 'gender',
                options: [
                  {
                    'value': 'male',
                    'label':
                        '♂ ${TranslationUtils.tr('unified_compliance_wizard_male')}',
                  },
                  {
                    'value': 'female',
                    'label':
                        '♀ ${TranslationUtils.tr('unified_compliance_wizard_female')}',
                  },
                  {
                    'value': 'other',
                    'label': TranslationUtils.tr(
                      'unified_compliance_wizard_other',
                    ),
                  },
                ],
              ),
              SizedBox(height: 14.h),
              _buildDatePickerInput(
                'dob',
                TranslationUtils.tr(
                  'unified_compliance_wizard_date_of_birth_dd_mm_yyyy',
                ),
                isRequired: true,
                prefixIcon: Icons.calendar_today_outlined,
              ),
            ],
          ),

          SizedBox(height: 20.h),

          // Card 2: Residential Address
          _buildPremiumSectionCard(
            title: TranslationUtils.tr(
              'unified_compliance_wizard_residential_address',
            ),
            icon: Icons.map_rounded,
            children: [
              _buildLocationDropdown(
                label: TranslationUtils.tr('register_country'),
                type: 'country',
                prefixIcon: Icons.public_rounded,
                isRequired: true,
                readOnly: controller.isCountryLocked,
              ),
              SizedBox(height: 14.h),
              _buildLocationDropdown(
                label: TranslationUtils.tr(
                  'unified_compliance_wizard_nationality',
                ),
                type: 'nationality',
                prefixIcon: Icons.flag_outlined,
                isRequired: true,
              ),
              SizedBox(height: 14.h),
              _buildLocationDropdown(
                label: TranslationUtils.tr('edit_profile_state'),
                type: 'state',
                prefixIcon: Icons.landscape_outlined,
                isRequired: true,
              ),
              SizedBox(height: 14.h),
              _buildLocationDropdown(
                label: TranslationUtils.tr('edit_profile_city'),
                type: 'city',
                prefixIcon: Icons.location_city_outlined,
                isRequired: true,
              ),
              SizedBox(height: 14.h),
              _buildFormInput(
                'address_1',
                TranslationUtils.tr('unified_compliance_wizard_address_line_1'),
                isRequired: true,
                prefixIcon: Icons.location_on_outlined,
              ),
              SizedBox(height: 14.h),
              _buildFormInput(
                'address_2',
                TranslationUtils.tr(
                  'unified_compliance_wizard_address_line_2_optional',
                ),
                prefixIcon: Icons.location_on_outlined,
              ),
              SizedBox(height: 14.h),
              _buildFormInput(
                'postcode',
                TranslationUtils.tr('unified_compliance_wizard_pincode_zip'),
                isRequired: true,
                prefixIcon: Icons.pin_drop_outlined,
              ),
            ],
          ),

          // Card 3: Compliance & Questionnaire, only while the form is due.
          if (controller.mustSubmitRegulation) ...[
            SizedBox(height: 20.h),
            _buildPremiumSectionCard(
              title: TranslationUtils.tr(
                'unified_compliance_wizard_compliance_information',
              ),
              icon: Icons.gavel_rounded,
              children: [_buildComplianceSchemaFields()],
            ),
          ],
        ],
      ),
    );
  }

  // Group inputs inside premium visual card containers
  Widget _buildPremiumSectionCard({
    required String title,
    required IconData icon,
    required List<Widget> children,
  }) {
    return Container(
      width: double.infinity,
      padding: EdgeInsets.all(16.w),
      decoration: BoxDecoration(
        color: _c.card,
        borderRadius: BorderRadius.circular(16.r),
        border: Border.all(color: _c.border, width: 0.8),
        boxShadow: [
          BoxShadow(
            color: _c.shadow,
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, color: _c.primary, size: 20.w),
              SizedBox(width: 8.w),
              Text(
                title,
                style: AppTextStyles.bodyText.copyWith(
                  fontSize: 14.5.sp,
                  fontWeight: FontWeight.w800,
                  color: _c.textPrimary,
                ),
              ),
            ],
          ),
          Divider(color: _c.border, thickness: 0.8, height: 24.h),
          ...children,
        ],
      ),
    );
  }

  // --- Dynamic Schema Mapping Renderers ---
  Widget _buildComplianceSchemaFields() {
    return Obx(() {
      // Register dependency on formAnswers so visibility recalculates when answers change
      // ignore: unused_local_variable
      final _deps = controller.formAnswers.values.toList();
      final isRejected =
          controller.reviewStatus.value.toLowerCase() == 'rejected';
      final offset = isRejected ? 1 : 0;

      return ListView.builder(
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        itemCount: controller.schemaFields.length + offset,
        itemBuilder: (context, index) {
          if (isRejected && index == 0) {
            return _RegulationRejectedBanner(
              notes: controller.reviewNotes.value,
            );
          }
          final field = controller.schemaFields[index - offset];
          if (field is! Map<String, dynamic>) return const SizedBox.shrink();

          if (!controller.isFieldVisible(field)) {
            return const SizedBox.shrink();
          }

          final type = field['field_type']?.toString() ?? '';
          final key = field['field_key']?.toString() ?? '';
          final label = field['label']?.toString() ?? '';
          final isRequired = field['is_required'] == true;

          if (type == 'info') {
            return Container(
              width: double.infinity,
              margin: EdgeInsets.symmetric(vertical: 14.h),
              padding: EdgeInsets.symmetric(horizontal: 12.w, vertical: 8.h),
              decoration: BoxDecoration(
                color: _c.primary.withValues(alpha: 0.06),
                borderRadius: BorderRadius.circular(8.r),
                border: Border.all(color: _c.primary.withValues(alpha: 0.2)),
              ),
              child: Text(
                label,
                style: AppTextStyles.bodyText.copyWith(
                  fontSize: 12.sp,
                  fontWeight: FontWeight.w800,
                  color: _c.primary,
                ),
              ),
            );
          }

          if (type == 'radio') {
            // The title selector (Mr/Mrs/...) is rendered as a normal
            // dropdown field with a bottom-sheet picker instead of the
            // segment-card style used for other radio fields.
            final List options =
                field['options'] is List ? field['options'] as List : [];
            if (key == 'title') {
              final currentVal = controller.formAnswers[key] ?? '';
              final selectedLabel =
                  options
                      .firstWhereOrNull(
                        (opt) => opt['value']?.toString() == currentVal,
                      )?['label']
                      ?.toString() ??
                  TranslationUtils.tr('unified_compliance_wizard_select');
              return Padding(
                padding: EdgeInsets.only(bottom: 16.h),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _buildInputLabel(label, isRequired),
                    SizedBox(height: 6.h),
                    GestureDetector(
                      onTap:
                          () => _showOptionsSelectorBottomSheet(
                            key,
                            label,
                            options,
                          ),
                      child: Container(
                        padding: EdgeInsets.symmetric(
                          horizontal: 12.w,
                          vertical: 12.h,
                        ),
                        decoration: BoxDecoration(
                          color: _c.textFieldBg,
                          borderRadius: BorderRadius.circular(10.r),
                          border: Border.all(color: _c.border),
                        ),
                        child: Row(
                          children: [
                            Icon(
                              Icons.person_outline_rounded,
                              color: _c.primary,
                              size: 16.w,
                            ),
                            SizedBox(width: 8.w),
                            Expanded(
                              child: Text(
                                selectedLabel,
                                style: AppTextStyles.bodyText.copyWith(
                                  fontSize: 12.5.sp,
                                  color:
                                      currentVal.isEmpty
                                          ? _c.textSecondary
                                          : _c.textPrimary,
                                  fontWeight:
                                      currentVal.isEmpty
                                          ? FontWeight.w400
                                          : FontWeight.w600,
                                ),
                              ),
                            ),
                            Icon(
                              Icons.unfold_more_rounded,
                              color: _c.textGrey,
                              size: 18.w,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              );
            }
            // Sleek horizontal visual selector cards for other radio fields
            return Padding(
              padding: EdgeInsets.only(bottom: 16.h),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _buildInputLabel(label, isRequired),
                  SizedBox(height: 6.h),
                  _buildVisualSelectableCards(key, options),
                ],
              ),
            );
          }

          if (type == 'select') {
            final List options =
                field['options'] is List ? field['options'] as List : [];
            final currentVal = controller.formAnswers[key] ?? '';
            final selectedLabel =
                options
                    .firstWhereOrNull(
                      (opt) => opt['value']?.toString() == currentVal,
                    )?['label']
                    ?.toString() ??
                TranslationUtils.tr('unified_compliance_wizard_select_option');

            return Padding(
              padding: EdgeInsets.only(bottom: 16.h),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _buildInputLabel(label, isRequired),
                  SizedBox(height: 6.h),
                  GestureDetector(
                    onTap:
                        () => _showOptionsSelectorBottomSheet(
                          key,
                          label,
                          options,
                        ),
                    child: Container(
                      padding: EdgeInsets.symmetric(
                        horizontal: 12.w,
                        vertical: 12.h,
                      ),
                      decoration: BoxDecoration(
                        color: _c.textFieldBg,
                        borderRadius: BorderRadius.circular(10.r),
                        border: Border.all(color: _c.border),
                      ),
                      child: Row(
                        children: [
                          Icon(
                            Icons.layers_outlined,
                            color: _c.primary,
                            size: 16.w,
                          ),
                          SizedBox(width: 8.w),
                          Expanded(
                            child: Text(
                              selectedLabel,
                              style: AppTextStyles.bodyText.copyWith(
                                fontSize: 12.5.sp,
                                color:
                                    currentVal.isEmpty
                                        ? _c.textSecondary
                                        : _c.textPrimary,
                                fontWeight:
                                    currentVal.isEmpty
                                        ? FontWeight.w400
                                        : FontWeight.w600,
                              ),
                            ),
                          ),
                          Icon(
                            Icons.unfold_more_rounded,
                            color: _c.textGrey,
                            size: 18.w,
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            );
          }

          return Padding(
            padding: EdgeInsets.only(bottom: 16.h),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _buildInputLabel(label, isRequired),
                SizedBox(height: 6.h),
                TextFormField(
                  initialValue: controller.formAnswers[key]?.toString() ?? '',
                  onChanged: (val) {
                    controller.formAnswers[key] = val;
                  },
                  inputFormatters: [
                    FilteringTextInputFormatter.allow(
                      RegExp(r'[a-zA-Z0-9\s\.,\-\/#@_]'),
                    ),
                  ],
                  style: AppTextStyles.bodyText.copyWith(
                    color: _c.textPrimary,
                    fontSize: 13.sp,
                    fontWeight: FontWeight.w600,
                  ),
                  decoration: InputDecoration(
                    hintText: TranslationUtils.tr(
                      'unified_compliance_wizard_enter_details',
                    ),
                    hintStyle: AppTextStyles.bodyText.copyWith(
                      color: _c.textSecondary,
                      fontSize: 12.sp,
                    ),
                    prefixIcon: Icon(
                      Icons.edit_note_rounded,
                      color: _c.primary,
                      size: 18.w,
                    ),
                    filled: true,
                    fillColor: _c.textFieldBg,
                    contentPadding: EdgeInsets.symmetric(
                      horizontal: 12.w,
                      vertical: 12.h,
                    ),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10.r),
                      borderSide: BorderSide(color: _c.border),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10.r),
                      borderSide: BorderSide(color: _c.border),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10.r),
                      borderSide: BorderSide(color: _c.primary, width: 1.5),
                    ),
                    errorBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10.r),
                      borderSide: BorderSide(color: AppColors.error),
                    ),
                  ),
                  validator: (value) {
                    if (isRequired && (value == null || value.trim().isEmpty)) {
                      return TranslationUtils.tr(
                        'unified_compliance_wizard_field_is_required',
                      );
                    }
                    return null;
                  },
                ),
              ],
            ),
          );
        },
      );
    });
  }

  // SLEEK visual tab card selectors for choice/radios (Yes/No card selector)
  Widget _buildVisualSelectableCards(String key, List options) {
    final currentVal = controller.formAnswers[key] ?? '';
    return Row(
      children:
          options.map((opt) {
            final String val = opt['value']?.toString() ?? '';
            final String label = opt['label']?.toString() ?? '';
            final isSelected = currentVal == val;

            return Expanded(
              child: GestureDetector(
                onTap: () {
                  controller.formAnswers[key] = val;
                },
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 200),
                  margin: EdgeInsetsDirectional.only(
                    end: opt == options.last ? 0 : 10.w,
                  ),
                  padding: EdgeInsets.symmetric(vertical: 12.h),
                  decoration: BoxDecoration(
                    color:
                        isSelected
                            ? _c.primary.withOpacity(0.06)
                            : _c.textFieldBg,
                    borderRadius: BorderRadius.circular(10.r),
                    border: Border.all(
                      color: isSelected ? _c.primary : _c.border,
                      width: isSelected ? 1.5 : 1.0,
                    ),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(
                        isSelected
                            ? Icons.check_circle_rounded
                            : Icons.radio_button_off_rounded,
                        color: isSelected ? _c.primary : _c.textGrey,
                        size: 16.w,
                      ),
                      SizedBox(width: 6.w),
                      Text(
                        label,
                        style: AppTextStyles.bodyText.copyWith(
                          fontSize: 12.5.sp,
                          fontWeight:
                              isSelected ? FontWeight.w700 : FontWeight.w600,
                          color: isSelected ? _c.primary : _c.textPrimary,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            );
          }).toList(),
    );
  }

  // --- Step 2 Layout (KYC Documents Upload) ---
  Widget _buildStep2Documents() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Green success details box
        Container(
          padding: EdgeInsets.all(12.w),
          decoration: BoxDecoration(
            color: AppColors.statusGreen.withValues(
              alpha: AppColors.isDarkMode ? 0.12 : 0.08,
            ),
            borderRadius: BorderRadius.circular(12.r),
            border: Border.all(
              color: AppColors.statusGreen.withValues(alpha: 0.3),
            ),
          ),
          child: Row(
            children: [
              Icon(
                Icons.check_circle,
                color: AppColors.statusGreenDark,
                size: 18.w,
              ),
              SizedBox(width: 10.w),
              Expanded(
                child: Text(
                  TranslationUtils.tr(
                    'unified_compliance_wizard_your_profile_details_have_been_saved',
                  ),
                  style: AppTextStyles.bodyText.copyWith(
                    fontSize: 12.sp,
                    color:
                        AppColors.isDarkMode
                            ? AppColors.statusGreen
                            : AppColors.successText,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
        ),
        SizedBox(height: 20.h),

        Text(
          TranslationUtils.tr(
            'unified_compliance_wizard_upload_verification_documents',
          ),
          style: AppTextStyles.bodyText.copyWith(
            fontSize: 15.sp,
            fontWeight: FontWeight.bold,
            color: _c.textPrimary,
          ),
        ),
        SizedBox(height: 2.h),
        Text(
          TranslationUtils.tr(
            'unified_compliance_wizard_supported_formats_jpg_png_pdf_max',
          ),
          style: AppTextStyles.bodyText.copyWith(
            fontSize: 11.sp,
            color: _c.textGrey,
            fontWeight: FontWeight.w500,
          ),
        ),
        SizedBox(height: 16.h),

        Obx(() {
          final config = controller.documentConfig.value;
          if (controller.isDocumentConfigLoading.value && config == null) {
            return Padding(
              padding: EdgeInsets.symmetric(vertical: 24.h),
              child: const Center(child: CircularProgressIndicator()),
            );
          }
          if (config == null &&
              controller.documentConfigError.value.isNotEmpty) {
            return _buildDocumentNotice(
              message: controller.documentConfigError.value,
              onRetry: controller.fetchDocumentConfig,
            );
          }
          if (config?.isProviderMode ?? false) {
            return _buildDocumentNotice(
              message: TranslationUtils.tr('kyc_doc_provider_mode'),
            );
          }
          return Column(
            children: [
              if (config?.isReupload ?? false) ...[
                _buildDocumentNotice(
                  message: TranslationUtils.tr('kyc_doc_reupload_hint'),
                ),
                SizedBox(height: 16.h),
              ],
              _buildUploadCard(
                category: kycIdProof,
                title: TranslationUtils.tr(
                  'unified_compliance_wizard_identity_document',
                ),
                subtitle: TranslationUtils.tr(
                  'unified_compliance_wizard_passport_national_id_or_driver_license',
                ),
              ),
              SizedBox(height: 16.h),
              _buildUploadCard(
                category: kycAddressProof,
                title: TranslationUtils.tr('kyc_address_proof'),
                subtitle: TranslationUtils.tr(
                  'unified_compliance_wizard_utility_bill_bank_statement_or_official',
                ),
              ),
            ],
          );
        }),
        SizedBox(height: 16.h),

        // Summary
        _buildUploadSummary(),
        SizedBox(height: 20.h),
      ],
    );
  }

  Widget _buildDocumentNotice({
    required String message,
    VoidCallback? onRetry,
  }) {
    return Container(
      width: double.infinity,
      padding: EdgeInsets.all(12.w),
      decoration: BoxDecoration(
        color: _c.primary.withValues(alpha: 0.06),
        borderRadius: BorderRadius.circular(12.r),
        border: Border.all(color: _c.primary.withValues(alpha: 0.2)),
      ),
      child: Row(
        children: [
          Icon(Icons.info_outline, color: _c.primary, size: 18.w),
          SizedBox(width: 8.w),
          Expanded(
            child: Text(
              message,
              style: AppTextStyles.bodyText.copyWith(
                fontSize: 12.sp,
                color: _c.textPrimary,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
          if (onRetry != null)
            TextButton(
              onPressed: onRetry,
              child: Text(TranslationUtils.tr('kyc_doc_retry')),
            ),
        ],
      ),
    );
  }

  /// One category (ID or address proof). With admin options it shows a
  /// dropdown and only the sides the picked option needs; on re-upload it
  /// shows each submitted side's status and asks only for the rejected ones.
  Widget _buildUploadCard({
    required String category,
    required String title,
    required String subtitle,
  }) {
    final config = controller.effectiveDocumentConfig;
    final options = config.optionsFor(category);
    final picked = controller.pickedOptionFor(category);
    final error = controller.documentErrors[category];
    final optionChanged = controller.optionChangedOnReupload(category);

    final submittedName = [kycSideFront, kycSideBack]
        .map(
          (side) =>
              config.documentFor(category, side)?.documentOptionName ?? '',
        )
        .firstWhere((name) => name.isNotEmpty, orElse: () => '');

    final visibleSides =
        [kycSideFront, kycSideBack].where((side) {
          if (config.isReupload && !optionChanged) {
            return config.documentFor(category, side) != null;
          }
          return controller.sideAcceptsUpload(category, side);
        }).toList();

    return Container(
      padding: EdgeInsets.all(16.w),
      decoration: BoxDecoration(
        color: _c.card,
        borderRadius: BorderRadius.circular(16.r),
        border: Border.all(color: _c.border, width: 0.8),
        boxShadow: [
          BoxShadow(
            color: _c.shadow,
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.description_outlined, color: _c.primary, size: 18.w),
              SizedBox(width: 8.w),
              Expanded(
                child: Text(
                  title,
                  style: AppTextStyles.bodyText.copyWith(
                    fontSize: 14.sp,
                    fontWeight: FontWeight.w800,
                    color: _c.textPrimary,
                  ),
                ),
              ),
            ],
          ),
          SizedBox(height: 2.h),
          Text(
            config.isReupload && options.isEmpty && submittedName.isNotEmpty
                ? submittedName
                : subtitle,
            style: AppTextStyles.bodyText.copyWith(
              fontSize: 11.sp,
              color: _c.textGrey,
              fontWeight: FontWeight.w500,
            ),
          ),
          if (options.isNotEmpty) ...[
            SizedBox(height: 12.h),
            _buildDocumentOptionDropdown(
              category,
              options,
              picked,
              enabled: controller.canChooseOption(category),
            ),
          ],
          SizedBox(height: 16.h),
          if (options.isNotEmpty && picked == null)
            Text(
              TranslationUtils.tr('kyc_doc_pick_document_first'),
              style: AppTextStyles.bodyText.copyWith(
                fontSize: 11.sp,
                color: _c.textGrey,
              ),
            )
          else
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (var i = 0; i < visibleSides.length; i++) ...[
                  if (i > 0) SizedBox(width: 12.w),
                  Expanded(
                    child: _buildDocumentSide(category, visibleSides[i]),
                  ),
                ],
                if (visibleSides.length == 1) ...[
                  SizedBox(width: 12.w),
                  const Expanded(child: SizedBox.shrink()),
                ],
              ],
            ),
          if (error != null) ...[
            SizedBox(height: 8.h),
            Text(
              error,
              style: AppTextStyles.bodyText.copyWith(
                fontSize: 11.sp,
                color: Theme.of(context).colorScheme.error,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildDocumentOptionDropdown(
    String category,
    List<KycDocumentOption> options,
    KycDocumentOption? picked, {
    required bool enabled,
  }) {
    return Container(
      padding: EdgeInsets.symmetric(horizontal: 12.w),
      decoration: BoxDecoration(
        color: enabled ? null : _c.surface,
        borderRadius: BorderRadius.circular(10.r),
        border: Border.all(color: _c.border),
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<String>(
          isExpanded: true,
          value: picked?.id,
          dropdownColor: _c.card,
          hint: Text(
            TranslationUtils.tr('kyc_doc_select_document_type'),
            style: AppTextStyles.bodyText.copyWith(
              fontSize: 13.sp,
              color: _c.textGrey,
            ),
          ),
          // A disabled DropdownButton shows the hint, not the value.
          disabledHint: Text(
            picked?.name ?? TranslationUtils.tr('kyc_doc_select_document_type'),
            overflow: TextOverflow.ellipsis,
            style: AppTextStyles.bodyText.copyWith(
              fontSize: 13.sp,
              color: _c.textGrey,
            ),
          ),
          items: [
            for (final option in options)
              DropdownMenuItem<String>(
                value: option.id,
                child: Text(
                  option.name,
                  overflow: TextOverflow.ellipsis,
                  style: AppTextStyles.bodyText.copyWith(
                    fontSize: 13.sp,
                    color: _c.textPrimary,
                  ),
                ),
              ),
          ],
          onChanged:
              enabled
                  ? (id) => controller.selectDocumentOption(
                    category,
                    options.firstWhereOrNull((option) => option.id == id),
                  )
                  : null,
        ),
      ),
    );
  }

  Widget _buildDocumentSide(String category, String side) {
    final config = controller.effectiveDocumentConfig;
    final label = TranslationUtils.tr(
      side == kycSideFront ? 'id_upload_front_side' : 'id_upload_back_side',
    );
    final submitted =
        controller.optionChangedOnReupload(category)
            ? null
            : config.documentFor(category, side);

    if (config.isReupload && submitted != null && !submitted.isRejected) {
      return _buildSideStatusTile(label, submitted.status);
    }

    final upload = _buildUploadBox(
      label: label,
      key: ComplianceController.uploadKeyFor(category, side),
      file: controller.fileFor(category, side).value,
      isRequired: controller.isSideRequired(category, side),
    );
    if (submitted == null ||
        !submitted.isRejected ||
        submitted.remark.isEmpty) {
      return upload;
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        upload,
        SizedBox(height: 6.h),
        Text(
          submitted.remark,
          style: AppTextStyles.bodyText.copyWith(
            fontSize: 11.sp,
            color: Theme.of(context).colorScheme.error,
            fontWeight: FontWeight.w500,
          ),
        ),
      ],
    );
  }

  Widget _buildSideStatusTile(String label, String status) {
    final isApproved = status == 'approved';
    final color =
        isApproved ? AppColors.statusGreenDark : AppColors.statusYellow;
    return Container(
      padding: EdgeInsets.all(12.w),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.06),
        borderRadius: BorderRadius.circular(12.r),
        border: Border.all(color: color.withValues(alpha: 0.3)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AppTextStyles.bodyText.copyWith(
              fontSize: 11.sp,
              color: _c.textGrey,
            ),
          ),
          SizedBox(height: 4.h),
          Row(
            children: [
              Icon(
                isApproved ? Icons.check_circle : Icons.schedule,
                color: color,
                size: 14.w,
              ),
              SizedBox(width: 4.w),
              Flexible(
                child: Text(
                  TranslationUtils.tr(
                    isApproved
                        ? 'kyc_doc_status_approved'
                        : 'kyc_doc_status_pending',
                  ),
                  overflow: TextOverflow.ellipsis,
                  style: AppTextStyles.bodyText.copyWith(
                    fontSize: 12.sp,
                    color: color,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildUploadBox({
    required String label,
    required String key,
    required File? file,
    required bool isRequired,
  }) {
    final hasFile = file != null;
    final isImage =
        hasFile &&
        (file.path.toLowerCase().endsWith('.png') ||
            file.path.toLowerCase().endsWith('.jpg') ||
            file.path.toLowerCase().endsWith('.jpeg'));

    return AspectRatio(
      aspectRatio: 1.25,
      child: GestureDetector(
        onTap: () => controller.pickDocument(key),
        child: Container(
          decoration: BoxDecoration(
            color: hasFile ? _c.primary.withOpacity(0.01) : _c.textFieldBg,
            borderRadius: BorderRadius.circular(12.r),
            border: Border.all(
              color: hasFile ? _c.primary : _c.border,
              width: hasFile ? 1.5 : 1.0,
            ),
          ),
          clipBehavior: Clip.antiAlias,
          child: Stack(
            fit: StackFit.expand,
            children: [
              if (hasFile) ...[
                if (isImage)
                  Image.file(file, fit: BoxFit.cover)
                else
                  Center(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          Icons.picture_as_pdf_rounded,
                          color: AppColors.error,
                          size: 36.w,
                        ),
                        SizedBox(height: 4.h),
                        Padding(
                          padding: EdgeInsets.symmetric(horizontal: 8.w),
                          child: Text(
                            file.path.split('/').last,
                            style: AppTextStyles.bodyText.copyWith(
                              fontSize: 10.sp,
                              color: _c.textPrimary,
                              fontWeight: FontWeight.w700,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            textAlign: TextAlign.center,
                          ),
                        ),
                      ],
                    ),
                  ),

                PositionedDirectional(
                  top: 6.h,
                  end: 6.w,
                  child: GestureDetector(
                    onTap: () {
                      controller.clearDocument(key);
                    },
                    child: Container(
                      padding: EdgeInsets.all(4.w),
                      decoration: BoxDecoration(
                        color: AppColors.error,
                        shape: BoxShape.circle,
                      ),
                      child: Icon(
                        Icons.delete_rounded,
                        color: AppColors.pureWhite,
                        size: 14.w,
                      ),
                    ),
                  ),
                ),

                Positioned(
                  bottom: 0,
                  left: 0,
                  right: 0,
                  child: Container(
                    padding: EdgeInsets.symmetric(vertical: 4.h),
                    color: AppColors.pureBlack.withValues(alpha: 0.65),
                    child: Text(
                      label,
                      style: AppTextStyles.bodyText.copyWith(
                        fontSize: 10.sp,
                        color: AppColors.pureWhite,
                        fontWeight: FontWeight.w700,
                      ),
                      textAlign: TextAlign.center,
                    ),
                  ),
                ),
              ] else ...[
                Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Container(
                      padding: EdgeInsets.all(8.w),
                      decoration: BoxDecoration(
                        color: _c.primary.withOpacity(0.08),
                        shape: BoxShape.circle,
                      ),
                      child: Icon(
                        Icons.add_a_photo_outlined,
                        color: _c.primary,
                        size: 20.w,
                      ),
                    ),
                    SizedBox(height: 6.h),
                    Text(
                      label,
                      style: AppTextStyles.bodyText.copyWith(
                        fontSize: 11.sp,
                        fontWeight: FontWeight.w700,
                        color: _c.textPrimary,
                      ),
                    ),
                    SizedBox(height: 4.h),
                    Container(
                      padding: EdgeInsets.symmetric(
                        horizontal: 6.w,
                        vertical: 2.h,
                      ),
                      decoration: BoxDecoration(
                        color:
                            isRequired
                                ? AppColors.error.withValues(alpha: 0.08)
                                : _c.textGrey.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(4.r),
                      ),
                      child: Text(
                        isRequired
                            ? TranslationUtils.tr(
                              'unified_compliance_wizard_required',
                            )
                            : TranslationUtils.tr('kyc_docs_screen_optional'),
                        style: AppTextStyles.bodyText.copyWith(
                          fontSize: 9.sp,
                          fontWeight: FontWeight.w800,
                          color: isRequired ? AppColors.error : _c.textGrey,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildUploadSummary() {
    return Container(
      width: double.infinity,
      padding: EdgeInsets.all(12.w),
      decoration: BoxDecoration(
        color: _c.surface,
        borderRadius: BorderRadius.circular(12.r),
        border: Border.all(color: _c.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            TranslationUtils.tr(
              'unified_compliance_wizard_upload_details_summary',
            ),
            style: AppTextStyles.bodyText.copyWith(
              fontSize: 13.sp,
              fontWeight: FontWeight.bold,
              color: _c.textPrimary,
            ),
          ),
          SizedBox(height: 8.h),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                TranslationUtils.tr(
                  'unified_compliance_wizard_required_documents_selected',
                ),
                style: AppTextStyles.bodyText.copyWith(
                  fontSize: 12.sp,
                  color: _c.textSecondary,
                ),
              ),
              Text(
                '${controller.getRequiredCount()}/2',
                style: AppTextStyles.bodyText.copyWith(
                  fontSize: 12.sp,
                  color: _c.textPrimary,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
          SizedBox(height: 6.h),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                TranslationUtils.tr(
                  'unified_compliance_wizard_optional_documents_selected',
                ),
                style: AppTextStyles.bodyText.copyWith(
                  fontSize: 12.sp,
                  color: _c.textSecondary,
                ),
              ),
              Text(
                '${controller.getOptionalCount()}/2',
                style: AppTextStyles.bodyText.copyWith(
                  fontSize: 12.sp,
                  color: _c.textPrimary,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
          SizedBox(height: 6.h),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                TranslationUtils.tr(
                  'unified_compliance_wizard_total_combined_upload_size',
                ),
                style: AppTextStyles.bodyText.copyWith(
                  fontSize: 12.sp,
                  color: _c.textSecondary,
                ),
              ),
              Text(
                controller.getUploadedSizeSummary(),
                style: AppTextStyles.bodyText.copyWith(
                  fontSize: 12.sp,
                  color: _c.textPrimary,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  // --- Step 3 Layout (Review Summary Screen before Final Submission) ---
  Widget _buildStep3Review() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Premium double check alert
        Container(
          padding: EdgeInsets.all(12.w),
          decoration: BoxDecoration(
            color: _c.primary.withOpacity(0.05),
            borderRadius: BorderRadius.circular(12.r),
            border: Border.all(color: _c.primary.withOpacity(0.3)),
          ),
          child: Row(
            children: [
              Icon(Icons.security_rounded, color: _c.primary, size: 20.w),
              SizedBox(width: 8.w),
              Expanded(
                child: Text(
                  TranslationUtils.tr(
                    'unified_compliance_wizard_please_confirm_that_all_details_entered',
                  ),
                  style: AppTextStyles.bodyText.copyWith(
                    fontSize: 11.5.sp,
                    color: _c.primary,
                    fontWeight: FontWeight.w700,
                    height: 1.3,
                  ),
                ),
              ),
            ],
          ),
        ),
        SizedBox(height: 20.h),

        // Profile & Address Card
        _buildReviewSectionCard(
          TranslationUtils.tr(
            'unified_compliance_wizard_profile_address_details',
          ),
          {
            TranslationUtils.tr(
              'unified_compliance_wizard_name',
            ): '${controller.formAnswers['first_name'] ?? ''} ${controller.formAnswers['last_name'] ?? ''}'
                    .trim(),
            TranslationUtils.tr('create_account_screen_email'):
                controller.formAnswers['email']?.toString() ?? '',
            TranslationUtils.tr('unified_compliance_wizard_mobile'):
                controller.formAnswers['mobile']?.toString() ?? '',
            TranslationUtils.tr(
              'unified_compliance_wizard_gender_date_of_birth',
            ): '${controller.formAnswers['gender']?.toString().toUpperCase() ?? ''} (${controller.formAnswers['dob'] ?? ''})',
            TranslationUtils.tr(
              'edit_profile_address',
            ): '${controller.formAnswers['address_1'] ?? ''}, ${controller.formAnswers['address_2'] ?? ''}'
                    .trim(),
            TranslationUtils.tr(
              'unified_compliance_wizard_city_state',
            ): '${controller.formAnswers['city_name'] ?? ''}, ${controller.formAnswers['state_name'] ?? ''}',
            TranslationUtils.tr(
              'unified_compliance_wizard_country_pincode',
            ): '${controller.formAnswers['country_name'] ?? ''} - ${controller.formAnswers['postcode'] ?? ''}',
          },
        ),
        SizedBox(height: 20.h),

        // Visual Documents Card
        _buildPremiumSectionCard(
          title: TranslationUtils.tr(
            'unified_compliance_wizard_identity_documents_proof',
          ),
          icon: Icons.badge_outlined,
          children: [
            _buildSelectedOptionLine(controller.selectedIdOption.value?.name),
            Row(
              children: [
                _buildDocumentReviewTile(
                  TranslationUtils.tr('kyc_id_proof_front'),
                  controller.idProofFront.value,
                  true,
                ),
                SizedBox(width: 10.w),
                _buildDocumentReviewTile(
                  TranslationUtils.tr('kyc_id_proof_back'),
                  controller.idProofBack.value,
                  false,
                ),
              ],
            ),
          ],
        ),
        SizedBox(height: 20.h),

        _buildPremiumSectionCard(
          title: TranslationUtils.tr(
            'unified_compliance_wizard_address_documents_proof',
          ),
          icon: Icons.home_work_outlined,
          children: [
            _buildSelectedOptionLine(
              controller.selectedAddressOption.value?.name,
            ),
            Row(
              children: [
                _buildDocumentReviewTile(
                  TranslationUtils.tr(
                    'unified_compliance_wizard_address_front',
                  ),
                  controller.addressProofFront.value,
                  true,
                ),
                SizedBox(width: 10.w),
                _buildDocumentReviewTile(
                  TranslationUtils.tr('unified_compliance_wizard_address_back'),
                  controller.addressProofBack.value,
                  false,
                ),
              ],
            ),
          ],
        ),
        SizedBox(height: 20.h),
      ],
    );
  }

  /// The document type picked on step 2; it is the one that gets uploaded.
  Widget _buildSelectedOptionLine(String? name) {
    if (name == null || name.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: EdgeInsets.only(bottom: 10.h),
      child: Row(
        children: [
          Icon(Icons.description_outlined, color: _c.primary, size: 16.w),
          SizedBox(width: 6.w),
          Expanded(
            child: Text(
              name,
              style: AppTextStyles.bodyText.copyWith(
                fontSize: 12.sp,
                fontWeight: FontWeight.w700,
                color: _c.textPrimary,
              ),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDocumentReviewTile(String title, File? file, bool isRequired) {
    final hasFile = file != null;
    return Expanded(
      child: Container(
        padding: EdgeInsets.symmetric(horizontal: 10.w, vertical: 12.h),
        decoration: BoxDecoration(
          color: hasFile ? _c.primary.withOpacity(0.04) : _c.textFieldBg,
          borderRadius: BorderRadius.circular(10.r),
          border: Border.all(
            color: hasFile ? _c.primary.withOpacity(0.4) : _c.border,
            width: hasFile ? 1.2 : 1.0,
          ),
        ),
        child: Row(
          children: [
            Icon(
              hasFile
                  ? Icons.check_circle_rounded
                  : (isRequired ? Icons.cancel_outlined : Icons.info_outline),
              color:
                  hasFile
                      ? AppColors.statusGreenDark
                      : (isRequired ? AppColors.error : _c.textGrey),
              size: 16.w,
            ),
            SizedBox(width: 8.w),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: AppTextStyles.bodyText.copyWith(
                      fontSize: 11.sp,
                      fontWeight: FontWeight.w800,
                      color: _c.textPrimary,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  SizedBox(height: 1.h),
                  Text(
                    hasFile
                        ? file.path
                            .split('/')
                            .last
                            .split('.')
                            .last
                            .toUpperCase()
                        : TranslationUtils.tr(
                          'unified_compliance_wizard_not_uploaded',
                        ),
                    style: AppTextStyles.bodyText.copyWith(
                      fontSize: 9.sp,
                      fontWeight: FontWeight.w800,
                      color: hasFile ? _c.primary : _c.textGrey,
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

  Widget _buildReviewSectionCard(String heading, Map<String, String> values) {
    return Container(
      width: double.infinity,
      padding: EdgeInsets.all(16.w),
      decoration: BoxDecoration(
        color: _c.card,
        borderRadius: BorderRadius.circular(16.r),
        border: Border.all(color: _c.border, width: 0.8),
        boxShadow: [
          BoxShadow(
            color: _c.shadow,
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.summarize_outlined, color: _c.primary, size: 18.w),
              SizedBox(width: 8.w),
              Text(
                heading,
                style: AppTextStyles.bodyText.copyWith(
                  fontSize: 14.sp,
                  fontWeight: FontWeight.bold,
                  color: _c.primary,
                ),
              ),
            ],
          ),
          Divider(color: _c.border, thickness: 0.8, height: 24.h),
          ...values.entries.map((e) {
            if (e.value.isEmpty || e.value.startsWith('-'))
              return const SizedBox.shrink();
            return Padding(
              padding: EdgeInsets.only(bottom: 10.h),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    flex: 4,
                    child: Text(
                      '${e.key}:',
                      style: AppTextStyles.bodyText.copyWith(
                        fontSize: 12.sp,
                        color: _c.textSecondary,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  Expanded(
                    flex: 6,
                    child: Text(
                      e.value,
                      style: AppTextStyles.bodyText.copyWith(
                        fontSize: 12.sp,
                        color: _c.textPrimary,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
            );
          }).toList(),
        ],
      ),
    );
  }

  // --- Step 4 Layout (Success Screen with Timeline Progress Tracker) ---
  Widget _buildStep4Complete() {
    return Container(
      padding: EdgeInsets.all(16.w),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          SizedBox(height: 20.h),
          // Glow design Checkmark circle icon
          Container(
            height: 90.w,
            width: 90.w,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: AppColors.statusGreen.withValues(
                alpha: AppColors.isDarkMode ? 0.12 : 0.08,
              ),
              border: Border.all(color: AppColors.statusGreen, width: 1.5),
              boxShadow: [
                BoxShadow(
                  color: AppColors.statusGreen.withValues(alpha: 0.15),
                  blurRadius: 16,
                  offset: const Offset(0, 8),
                ),
              ],
            ),
            child: Icon(
              Icons.check_rounded,
              color: AppColors.statusGreen,
              size: 48.sp,
            ),
          ),
          SizedBox(height: 20.h),
          Text(
            TranslationUtils.tr(
              'unified_compliance_wizard_verification_request_submitted',
            ),
            style: AppTextStyles.bodyText.copyWith(
              fontSize: 17.sp,
              fontWeight: FontWeight.w800,
              color: _c.textPrimary,
              letterSpacing: 0.3,
            ),
            textAlign: TextAlign.center,
          ),
          SizedBox(height: 8.h),
          Text(
            TranslationUtils.tr(
              'unified_compliance_wizard_your_profile_details_and_documents_are',
            ),
            style: AppTextStyles.bodyText.copyWith(
              fontSize: 12.sp,
              color: _c.textGrey,
              fontWeight: FontWeight.w500,
              height: 1.35,
            ),
            textAlign: TextAlign.center,
          ),
          SizedBox(height: 28.h),

          // Innovative Verification Progress Card Tracker
          Container(
            padding: EdgeInsets.all(16.w),
            decoration: BoxDecoration(
              color: _c.card,
              borderRadius: BorderRadius.circular(16.r),
              border: Border.all(color: _c.border, width: 0.8),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  TranslationUtils.tr(
                    'unified_compliance_wizard_verification_timeline_progress',
                  ),
                  style: AppTextStyles.bodyText.copyWith(
                    fontSize: 13.sp,
                    fontWeight: FontWeight.bold,
                    color: _c.textPrimary,
                  ),
                ),
                SizedBox(height: 16.h),
                _buildTimelineStep(
                  label: TranslationUtils.tr(
                    'unified_compliance_wizard_profile_information_submitted',
                  ),
                  desc: TranslationUtils.tr(
                    'compliance_controller_regulation_questionnaire_saved_successfully',
                  ),
                  isCompleted: true,
                  isActive: false,
                ),
                _buildTimelineStep(
                  label: TranslationUtils.tr(
                    'unified_compliance_wizard_kyc_document_proofs_uploaded',
                  ),
                  desc: TranslationUtils.tr(
                    'unified_compliance_wizard_identity_and_address_proof_attached',
                  ),
                  isCompleted: true,
                  isActive: false,
                ),
                _buildTimelineStep(
                  label: TranslationUtils.tr(
                    'unified_compliance_wizard_account_under_compliance_review',
                  ),
                  desc: TranslationUtils.tr(
                    'unified_compliance_wizard_average_verification_time_2_4_business',
                  ),
                  isCompleted: false,
                  isActive: true,
                ),
                _buildTimelineStep(
                  label: TranslationUtils.tr(
                    'unified_compliance_wizard_verification_approved',
                  ),
                  desc: TranslationUtils.tr(
                    'unified_compliance_wizard_access_deposit_transfer_and_trading_features',
                  ),
                  isCompleted: false,
                  isActive: false,
                  isLast: true,
                ),
              ],
            ),
          ),
          SizedBox(height: 36.h),

          // Finish Done Button
          SizedBox(
            width: double.infinity,
            height: 46.h,
            child: ElevatedButton(
              onPressed: _leaveWizard,
              style: ElevatedButton.styleFrom(
                backgroundColor: _c.primary,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10.r),
                ),
                elevation: 0,
              ),
              child: Text(
                TranslationUtils.tr('navigation_done'),
                style: AppTextStyles.bodyText.copyWith(
                  fontSize: 14.sp,
                  fontWeight: FontWeight.w700,
                  color: _c.onPrimary,
                ),
              ),
            ),
          ),
          SizedBox(height: 12.h),
        ],
      ),
    );
  }

  Widget _buildTimelineStep({
    required String label,
    required String desc,
    required bool isCompleted,
    required bool isActive,
    bool isLast = false,
  }) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Column(
          children: [
            Container(
              width: 20.w,
              height: 20.h,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color:
                    isCompleted
                        ? AppColors.statusGreenDark
                        : isActive
                        ? _c.primary
                        : _c.border,
                border: Border.all(
                  color:
                      isCompleted
                          ? AppColors.statusGreenDark
                          : isActive
                          ? _c.primary
                          : _c.border,
                  width: 1.5,
                ),
              ),
              child: Center(
                child:
                    isCompleted
                        ? Icon(
                          Icons.check_rounded,
                          color: AppColors.pureWhite,
                          size: 12.w,
                        )
                        : isActive
                        ? Container(
                          width: 6.w,
                          height: 6.h,
                          decoration: BoxDecoration(
                            color: _c.onPrimary,
                            shape: BoxShape.circle,
                          ),
                        )
                        : const SizedBox.shrink(),
              ),
            ),
            if (!isLast)
              Container(
                width: 1.5.w,
                height: 36.h,
                color: isCompleted ? AppColors.statusGreen : _c.border,
              ),
          ],
        ),
        SizedBox(width: 12.w),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: AppTextStyles.bodyText.copyWith(
                  fontSize: 12.5.sp,
                  fontWeight: FontWeight.w700,
                  color: isCompleted || isActive ? _c.textPrimary : _c.textGrey,
                ),
              ),
              SizedBox(height: 1.h),
              Text(
                desc,
                style: AppTextStyles.bodyText.copyWith(
                  fontSize: 10.5.sp,
                  color: _c.textGrey,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  // --- Dynamic Bottom Action Bar ---
  Widget _buildShuftiFinishedButton() {
    final isBusy = controller.isLoading.value;
    return ElevatedButton(
      onPressed:
          isBusy || controller.shuftiVerification.value == null
              ? null
              : controller.confirmShuftiFinished,
      style: ElevatedButton.styleFrom(
        backgroundColor: _c.primary,
        disabledBackgroundColor: _c.border,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(10.r),
        ),
        elevation: 0,
      ),
      child:
          isBusy
              ? ButtonLoadingWidget(size: 20.0, color: _c.onPrimary)
              : Text(
                TranslationUtils.tr('kyc_shufti_finished'),
                style: AppTextStyles.bodyText.copyWith(
                  fontSize: 14.sp,
                  fontWeight: FontWeight.w700,
                  color: _c.onPrimary,
                ),
              ),
    );
  }

  Widget? _buildBottomActionBar(int step) {
    if (step == 3) return null; // Complete page manages its own Done button

    return SafeArea(
      bottom: true,
      child: Container(
        padding: EdgeInsetsDirectional.only(
          start: 16.w,
          end: 16.w,
          top: 12.h,
          bottom: 12.h,
        ),
        decoration: BoxDecoration(
          color: _c.card,
          border: Border(top: BorderSide(color: _c.border, width: 0.5)),
          boxShadow: [
            BoxShadow(
              color: _c.shadow,
              blurRadius: 4,
              offset: const Offset(0, -2),
            ),
          ],
        ),
        child: Row(
          mainAxisSize: MainAxisSize.max,
          children: [
            if (step == 0)
              Expanded(
                child: SizedBox(
                  height: 46.h,
                  child: ElevatedButton(
                    onPressed:
                        controller.isLoading.value
                            ? null
                            : () async {
                              if (_formKey.currentState?.validate() ?? false) {
                                FocusScope.of(context).unfocus();
                                await controller.submitProfileStep();
                              }
                            },
                    style: ElevatedButton.styleFrom(
                      backgroundColor: _c.primary,
                      disabledBackgroundColor: _c.border,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10.r),
                      ),
                      elevation: 0,
                    ),
                    child:
                        controller.isLoading.value
                            ? ButtonLoadingWidget(
                              size: 20.0,
                              color: _c.onPrimary,
                            )
                            : Text(
                              TranslationUtils.tr(
                                'unified_compliance_wizard_update_profile_continue',
                              ),
                              style: AppTextStyles.bodyText.copyWith(
                                fontSize: 14.sp,
                                fontWeight: FontWeight.w700,
                                color: _c.onPrimary,
                              ),
                            ),
                  ),
                ),
              ),
            if (step == 1) ...[
              // Back to step 1 only while it still has something to save.
              if (controller.canEditProfile) ...[
                OutlinedButton(
                  onPressed: () {
                    controller.currentStep.value = 0;
                  },
                  style: OutlinedButton.styleFrom(
                    // The app theme's infinite min width breaks inside a Row.
                    minimumSize: Size(0, 46.h),
                    side: BorderSide(color: _c.border),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10.r),
                    ),
                    padding: EdgeInsets.symmetric(
                      horizontal: 20.w,
                      vertical: 12.h,
                    ),
                  ),
                  child: Text(
                    TranslationUtils.tr('legal_docs_back'),
                    style: AppTextStyles.bodyText.copyWith(
                      color: _c.textPrimary,
                      fontSize: 13.sp,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                SizedBox(width: 12.w),
              ],
              Expanded(
                child: SizedBox(
                  height: 46.h,
                  child:
                      _isShufti
                          ? _buildShuftiFinishedButton()
                          : ElevatedButton(
                            onPressed:
                                !controller.hasRequiredDocuments
                                    ? null
                                    : () {
                                      controller.currentStep.value =
                                          2; // Move to Review
                                    },
                            style: ElevatedButton.styleFrom(
                              backgroundColor: _c.primary,
                              disabledBackgroundColor: _c.border,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(10.r),
                              ),
                              elevation: 0,
                            ),
                            child: Text(
                              TranslationUtils.tr(
                                'unified_compliance_wizard_continue_to_review',
                              ),
                              style: AppTextStyles.bodyText.copyWith(
                                fontSize: 14.sp,
                                fontWeight: FontWeight.w700,
                                color: _c.onPrimary,
                              ),
                            ),
                          ),
                ),
              ),
            ],
            if (step == 2) ...[
              OutlinedButton(
                onPressed: () {
                  controller.currentStep.value = 1;
                },
                style: OutlinedButton.styleFrom(
                  minimumSize: Size(0, 46.h),
                  side: BorderSide(color: _c.border),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10.r),
                  ),
                  padding: EdgeInsets.symmetric(
                    horizontal: 20.w,
                    vertical: 12.h,
                  ),
                ),
                child: Text(
                  TranslationUtils.tr('unified_compliance_wizard_edit_info'),
                  style: AppTextStyles.bodyText.copyWith(
                    color: _c.textPrimary,
                    fontSize: 13.sp,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              SizedBox(width: 12.w),
              Expanded(
                child: SizedBox(
                  height: 46.h,
                  child: ElevatedButton(
                    onPressed:
                        controller.isLoading.value
                            ? null
                            : () async {
                              final success =
                                  await controller.submitDocuments();
                              if (success) {
                                controller.currentStep.value = 3;
                              }
                            },
                    style: ElevatedButton.styleFrom(
                      backgroundColor: _c.primary,
                      disabledBackgroundColor: _c.border,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10.r),
                      ),
                      elevation: 0,
                    ),
                    child:
                        controller.isLoading.value
                            ? ButtonLoadingWidget(
                              size: 20.0,
                              color: _c.onPrimary,
                            )
                            : Text(
                              TranslationUtils.tr(
                                'unified_compliance_wizard_confirm_submit',
                              ),
                              style: AppTextStyles.bodyText.copyWith(
                                fontSize: 14.sp,
                                fontWeight: FontWeight.w700,
                                color: _c.onPrimary,
                              ),
                            ),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  // --- Form Input Builders ---

  Widget _buildFormInput(
    String key,
    String label, {
    bool isRequired = false,
    bool readOnly = false,
    bool isPhone = false,
    required IconData prefixIcon,
  }) {
    final isMobileField = key == 'mobile';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildInputLabel(label, isRequired),
        SizedBox(height: 6.h),
        TextFormField(
          initialValue: controller.formAnswers[key]?.toString() ?? '',
          readOnly: readOnly,
          onChanged: (val) {
            controller.formAnswers[key] = val;
            if (isMobileField) {
              controller.checkMobileAvailability(val, _selectedCountryCode);
            }
          },
          keyboardType:
              isPhone
                  ? TextInputType.phone
                  : (key == 'postcode'
                      ? TextInputType.number
                      : TextInputType.text),
          inputFormatters: [
            if (key == 'postcode')
              FilteringTextInputFormatter.digitsOnly
            else if (!isPhone &&
                !key.contains('email') &&
                !key.contains('address'))
              FilteringTextInputFormatter.allow(RegExp(r'[a-zA-Z\s]')),
          ],
          style: AppTextStyles.bodyText.copyWith(
            color: readOnly ? _c.textGrey : _c.textPrimary,
            fontSize: 13.sp,
            fontWeight: FontWeight.w600,
          ),
          decoration: InputDecoration(
            hintText:
                readOnly
                    ? ''
                    : TranslationUtils.tr('unified_compliance_wizard_enter'),
            hintStyle: AppTextStyles.bodyText.copyWith(
              color: _c.textSecondary,
              fontSize: 12.sp,
            ),
            prefixIcon:
                isMobileField && !readOnly
                    ? InkWell(
                      onTap: () {
                        showCountryPicker(
                          context: context,
                          showPhoneCode: true,
                          onSelect: (Country country) {
                            setState(() {
                              _selectedCountryCode = "+${country.phoneCode}";
                              _selectedCountryFlag = country.flagEmoji;
                            });
                            final currentVal =
                                controller.formAnswers[key]?.toString() ?? '';
                            if (currentVal.isNotEmpty) {
                              controller.checkMobileAvailability(
                                currentVal,
                                _selectedCountryCode,
                              );
                            }
                          },
                        );
                      },
                      child: Padding(
                        padding: EdgeInsets.symmetric(horizontal: 10.w),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              _selectedCountryFlag,
                              style: TextStyle(fontSize: 16.sp),
                            ),
                            SizedBox(width: 4.w),
                            Text(
                              _selectedCountryCode,
                              style: AppTextStyles.bodyText.copyWith(
                                fontSize: 13.sp,
                                fontWeight: FontWeight.w600,
                                color: _c.textPrimary,
                              ),
                            ),
                            Icon(
                              Icons.arrow_drop_down,
                              color: _c.textGrey,
                              size: 20.w,
                            ),
                            Container(
                              height: 20.h,
                              width: 1.w,
                              color: _c.border,
                              margin: EdgeInsetsDirectional.only(
                                start: 4.w,
                                end: 4.w,
                              ),
                            ),
                          ],
                        ),
                      ),
                    )
                    : Icon(prefixIcon, color: _c.primary, size: 18.w),
            filled: true,
            fillColor: readOnly ? _c.surface : _c.textFieldBg,
            contentPadding: EdgeInsets.symmetric(
              horizontal: 12.w,
              vertical: 12.h,
            ),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(10.r),
              borderSide: BorderSide(color: _c.border),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(10.r),
              borderSide: BorderSide(color: _c.border),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(10.r),
              borderSide: BorderSide(color: _c.primary, width: 1.5),
            ),
            errorBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(10.r),
              borderSide: BorderSide(color: AppColors.error),
            ),
          ),
          validator: (value) {
            // Read-only values come from the account and can't be fixed here.
            if (isRequired &&
                !readOnly &&
                (value == null || value.trim().isEmpty)) {
              return TranslationUtils.tr('unified_compliance_wizard_required');
            }
            return null;
          },
        ),
        if (isMobileField && !readOnly)
          Obx(() {
            if (controller.isCheckingMobile.value) {
              return Padding(
                padding: EdgeInsetsDirectional.only(top: 4.h, start: 4.w),
                child: Row(
                  children: [
                    SizedBox(
                      width: 10.w,
                      height: 10.h,
                      child: CircularProgressIndicator(
                        strokeWidth: 1.5,
                        valueColor: AlwaysStoppedAnimation(_c.primary),
                      ),
                    ),
                    SizedBox(width: 6.w),
                    Text(
                      TranslationUtils.tr(
                        'unified_compliance_wizard_checking_availability',
                      ),
                      style: AppTextStyles.bodyText.copyWith(
                        fontSize: 11.sp,
                        color: _c.textGrey,
                      ),
                    ),
                  ],
                ),
              );
            }
            if (!controller.isMobileAvailable.value &&
                controller.mobileError.value.isNotEmpty) {
              return Padding(
                padding: EdgeInsetsDirectional.only(top: 4.h, start: 4.w),
                child: Text(
                  controller.mobileError.value,
                  style: AppTextStyles.bodyText.copyWith(
                    fontSize: 11.sp,
                    color: AppColors.error,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              );
            }
            return const SizedBox.shrink();
          }),
      ],
    );
  }

  // Dropdown field that opens the bottom-sheet options picker on tap.
  // Used for Title/Gender and other radio-style fields where the choice
  // list is small enough for a sheet but the segment-card row would be
  // cramped on smaller screens.
  Widget _buildOptionsDropdownField({
    required String label,
    required String fieldKey,
    required List<Map<String, String>> options,
    IconData prefixIcon = Icons.expand_circle_down_outlined,
  }) {
    final currentVal = controller.formAnswers[fieldKey]?.toString() ?? '';
    final selectedLabel =
        options
            .firstWhereOrNull((opt) => opt['value'] == currentVal)?['label']
            ?.toString() ??
        TranslationUtils.tr('unified_compliance_wizard_select');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildLabelText('$label *'),
        SizedBox(height: 6.h),
        GestureDetector(
          onTap:
              () => _showOptionsSelectorBottomSheet(fieldKey, label, options),
          child: Container(
            padding: EdgeInsets.symmetric(horizontal: 12.w, vertical: 14.h),
            decoration: BoxDecoration(
              color: _c.textFieldBg,
              borderRadius: BorderRadius.circular(10.r),
              border: Border.all(color: _c.border),
            ),
            child: Row(
              children: [
                Icon(prefixIcon, color: _c.primary, size: 16.w),
                SizedBox(width: 8.w),
                Expanded(
                  child: Text(
                    selectedLabel,
                    style: AppTextStyles.bodyText.copyWith(
                      fontSize: 13.sp,
                      color:
                          currentVal.isEmpty
                              ? _c.textSecondary
                              : _c.textPrimary,
                      fontWeight:
                          currentVal.isEmpty
                              ? FontWeight.w400
                              : FontWeight.w600,
                    ),
                  ),
                ),
                Icon(Icons.unfold_more_rounded, color: _c.textGrey, size: 18.w),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildDatePickerInput(
    String key,
    String label, {
    bool isRequired = false,
    required IconData prefixIcon,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildInputLabel(label, isRequired),
        SizedBox(height: 6.h),
        GestureDetector(
          onTap: () async {
            final now = DateTime.now();
            final lastDate = DateTime(now.year - 18, now.month, now.day);
            final firstDate = DateTime(1930);

            // Clamp initialDate into [firstDate, lastDate]. The RxMap may
            // hold a stale value populated by the API / autofill (e.g. a
            // stored DOB that's now out of range) — without clamping,
            // showDatePicker throws and the picker silently fails to open.
            final raw = controller.formAnswers[key]?.toString() ?? '';
            final parsed = DateTime.tryParse(raw);
            DateTime initial = lastDate;
            if (parsed != null) {
              if (parsed.isBefore(firstDate)) {
                initial = firstDate;
              } else if (parsed.isAfter(lastDate)) {
                initial = lastDate;
              } else {
                initial = parsed;
              }
            }

            final picked = await showDatePicker(
              context: context,
              initialDate: initial,
              firstDate: firstDate,
              lastDate: lastDate,
            );
            if (picked != null) {
              controller.formAnswers[key] =
                  picked.toIso8601String().split('T')[0];
            }
          },
          child: Container(
            padding: EdgeInsets.symmetric(horizontal: 12.w, vertical: 12.h),
            decoration: BoxDecoration(
              color: _c.textFieldBg,
              borderRadius: BorderRadius.circular(10.r),
              border: Border.all(color: _c.border),
            ),
            child: Row(
              children: [
                Icon(prefixIcon, color: _c.primary, size: 18.w),
                SizedBox(width: 8.w),
                // Wrap in Obx so the displayed date refreshes when
                // formAnswers[key] changes. Without this, picking a date
                // mutates the RxMap but the Text widget never rebuilds.
                Expanded(
                  child: Obx(() {
                    final v = controller.formAnswers[key]?.toString() ?? '';
                    return Text(
                      v.isNotEmpty
                          ? v
                          : TranslationUtils.tr(
                            'unified_compliance_wizard_select_date_of_birth',
                          ),
                      style: AppTextStyles.bodyText.copyWith(
                        fontSize: 13.sp,
                        color: v.isEmpty ? _c.textSecondary : _c.textPrimary,
                        fontWeight:
                            v.isEmpty ? FontWeight.w400 : FontWeight.w600,
                      ),
                    );
                  }),
                ),
                Icon(
                  Icons.calendar_month_rounded,
                  color: _c.textGrey,
                  size: 16.w,
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildLabelText(String text) {
    return Text(
      text,
      style: AppTextStyles.bodyText.copyWith(
        fontSize: 12.sp,
        fontWeight: FontWeight.w700,
        color: _c.textPrimary,
      ),
    );
  }

  Widget _buildInputLabel(String label, bool isRequired) {
    return RichText(
      text: TextSpan(
        text: label,
        style: AppTextStyles.bodyText.copyWith(
          fontSize: 12.sp,
          fontWeight: FontWeight.w700,
          color: _c.textPrimary,
        ),
        children: [
          if (isRequired)
            TextSpan(
              text: ' *',
              style: AppTextStyles.bodyText.copyWith(
                color: AppColors.error,
                fontWeight: FontWeight.bold,
              ),
            ),
        ],
      ),
    );
  }

  void _showOptionsSelectorBottomSheet(String key, String title, List options) {
    Get.bottomSheet(
      ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.of(context).size.height * 0.6,
        ),
        child: Container(
          decoration: BoxDecoration(
            color: _c.card,
            borderRadius: BorderRadius.vertical(top: Radius.circular(20.r)),
          ),
          padding: EdgeInsets.symmetric(vertical: 16.h),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 36.w,
                height: 4.h,
                decoration: BoxDecoration(
                  color: _c.border,
                  borderRadius: BorderRadius.circular(2.r),
                ),
              ),
              SizedBox(height: 12.h),
              Text(
                title,
                style: AppTextStyles.bodyText.copyWith(
                  fontSize: 15.sp,
                  fontWeight: FontWeight.bold,
                  color: _c.textPrimary,
                ),
              ),
              Divider(color: _c.border, height: 20.h),
              Flexible(
                child: ListView.builder(
                  shrinkWrap: true,
                  itemCount: options.length,
                  itemBuilder: (context, index) {
                    final opt = options[index];
                    final val = opt['value']?.toString() ?? '';
                    final lbl = opt['label']?.toString() ?? '';
                    final isSel = controller.formAnswers[key] == val;

                    return ListTile(
                      contentPadding: EdgeInsets.symmetric(horizontal: 20.w),
                      onTap: () {
                        controller.formAnswers[key] = val;
                        Get.back();
                      },
                      title: Text(
                        lbl,
                        style: AppTextStyles.bodyText.copyWith(
                          fontSize: 14.sp,
                          color: isSel ? _c.primary : _c.textPrimary,
                          fontWeight: isSel ? FontWeight.bold : FontWeight.w600,
                        ),
                      ),
                      trailing:
                          isSel
                              ? Icon(
                                Icons.check_circle,
                                color: _c.primary,
                                size: 20.w,
                              )
                              : null,
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
      barrierColor: AppColors.pureBlack.withValues(alpha: 0.4),
      isScrollControlled: true,
    );
  }

  Widget _buildLocationDropdown({
    required String label,
    required String type,
    required IconData prefixIcon,
    required bool isRequired,
    bool readOnly = false,
  }) {
    return Obx(() {
      String displayValue = '';
      VoidCallback? onTap;

      if (type == 'country') {
        displayValue =
            controller.dropdownService.selectedCountry.value?.name ?? '';
        onTap = readOnly ? null : () => _showCountryOptions();
      } else if (type == 'nationality') {
        displayValue = controller.formAnswers['nationality']?.toString() ?? '';
        onTap = () => _showNationalityOptions();
      } else if (type == 'state') {
        displayValue =
            controller.dropdownService.selectedState.value?.name ?? '';
        final hasCountry =
            controller.dropdownService.selectedCountry.value != null;
        onTap =
            hasCountry
                ? () => _showStateOptions()
                : () {
                  CustomToastService.showWarning(
                    message: TranslationUtils.tr(
                      'unified_compliance_wizard_please_select_country_first',
                    ),
                  );
                };
      } else if (type == 'city') {
        displayValue =
            controller.dropdownService.selectedCity.value?.name ?? '';
        final hasState = controller.dropdownService.selectedState.value != null;
        onTap =
            hasState
                ? () => _showCityOptions()
                : () {
                  CustomToastService.showWarning(
                    message: TranslationUtils.tr(
                      'unified_compliance_wizard_please_select_state_first',
                    ),
                  );
                };
      }

      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildInputLabel(label, isRequired),
          SizedBox(height: 6.h),
          GestureDetector(
            onTap: readOnly ? null : onTap,
            child: Container(
              padding: EdgeInsets.symmetric(horizontal: 12.w, vertical: 12.h),
              decoration: BoxDecoration(
                color: readOnly ? _c.surface : _c.textFieldBg,
                borderRadius: BorderRadius.circular(10.r),
                border: Border.all(color: _c.border),
              ),
              child: Row(
                children: [
                  Icon(prefixIcon, color: _c.primary, size: 18.w),
                  SizedBox(width: 8.w),
                  Expanded(
                    child: Text(
                      displayValue.isNotEmpty
                          ? displayValue
                          : TranslationUtils.tr(
                            'unified_compliance_wizard_select',
                          ),
                      style: AppTextStyles.bodyText.copyWith(
                        fontSize: 12.5.sp,
                        color:
                            (displayValue.isEmpty || readOnly)
                                ? _c.textSecondary
                                : _c.textPrimary,
                        fontWeight:
                            displayValue.isEmpty
                                ? FontWeight.w400
                                : FontWeight.w600,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  if (!readOnly)
                    Icon(
                      Icons.arrow_drop_down_rounded,
                      color: _c.textGrey,
                      size: 20.w,
                    ),
                ],
              ),
            ),
          ),
        ],
      );
    });
  }

  void _showCountryOptions() {
    final TextEditingController searchController = TextEditingController();
    final RxList<CountryModel> filteredCountries = <CountryModel>[].obs;

    filteredCountries.value = List.from(controller.dropdownService.countries);

    Get.bottomSheet(
      ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.of(context).size.height * 0.6,
        ),
        child: Container(
          decoration: BoxDecoration(
            color: _c.card,
            borderRadius: BorderRadius.vertical(top: Radius.circular(20.r)),
          ),
          padding: EdgeInsets.all(20.w),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 40.w,
                height: 4.h,
                decoration: BoxDecoration(
                  color: _c.border,
                  borderRadius: BorderRadius.circular(2.r),
                ),
              ),
              SizedBox(height: 16.h),
              Text(
                TranslationUtils.tr('edit_profile_select_country'),
                style: AppTextStyles.bodyText.copyWith(
                  fontSize: 16.sp,
                  fontWeight: FontWeight.bold,
                  color: _c.textPrimary,
                ),
              ),
              SizedBox(height: 16.h),
              TextField(
                controller: searchController,
                style: AppTextStyles.bodyText.copyWith(
                  color: _c.textPrimary,
                  fontSize: 13.sp,
                ),
                decoration: InputDecoration(
                  hintText: TranslationUtils.tr(
                    'edit_profile_search_countries',
                  ),
                  hintStyle: AppTextStyles.bodyText.copyWith(
                    color: _c.textSecondary,
                    fontSize: 12.sp,
                  ),
                  prefixIcon: Icon(
                    Icons.search,
                    color: _c.textGrey,
                    size: 18.w,
                  ),
                  filled: true,
                  fillColor: _c.textFieldBg,
                  contentPadding: EdgeInsets.symmetric(
                    horizontal: 12.w,
                    vertical: 12.h,
                  ),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10.r),
                    borderSide: BorderSide(color: _c.border),
                  ),
                ),
                onChanged: (value) {
                  filteredCountries.value =
                      controller.dropdownService.countries
                          .where(
                            (country) => (country.name ?? '')
                                .toLowerCase()
                                .contains(value.toLowerCase()),
                          )
                          .toList();
                },
              ),
              SizedBox(height: 16.h),
              Flexible(
                child: Obx(
                  () => ListView.builder(
                    shrinkWrap: true,
                    itemCount: filteredCountries.length,
                    itemBuilder: (context, index) {
                      final country = filteredCountries[index];
                      return ListTile(
                        leading: Text(
                          country.emoji ?? '',
                          style: AppTextStyles.bodyText.copyWith(
                            fontSize: 22.sp,
                          ),
                        ),
                        title: Text(
                          country.name ?? '',
                          style: AppTextStyles.bodyText.copyWith(
                            color: _c.textPrimary,
                            fontSize: 13.sp,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        onTap: () {
                          controller.dropdownService.selectCountry(country);
                          Get.back();
                        },
                      );
                    },
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
    );
  }

  void _showNationalityOptions() {
    final searchController = TextEditingController();
    final filteredCountries = controller.dropdownService.countries.toList().obs;

    Get.bottomSheet(
      ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.of(context).size.height * 0.6,
        ),
        child: Container(
          decoration: BoxDecoration(
            color: _c.card,
            borderRadius: BorderRadius.vertical(top: Radius.circular(20.r)),
          ),
          padding: EdgeInsets.all(20.w),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 40.w,
                height: 4.h,
                decoration: BoxDecoration(
                  color: _c.border,
                  borderRadius: BorderRadius.circular(2.r),
                ),
              ),
              SizedBox(height: 16.h),
              Text(
                TranslationUtils.tr(
                  'unified_compliance_wizard_select_nationality',
                ),
                style: AppTextStyles.bodyText.copyWith(
                  fontSize: 16.sp,
                  fontWeight: FontWeight.bold,
                  color: _c.textPrimary,
                ),
              ),
              SizedBox(height: 16.h),
              TextField(
                controller: searchController,
                style: AppTextStyles.bodyText.copyWith(
                  color: _c.textPrimary,
                  fontSize: 13.sp,
                ),
                decoration: InputDecoration(
                  hintText: TranslationUtils.tr(
                    'unified_compliance_wizard_search_nationalities',
                  ),
                  hintStyle: AppTextStyles.bodyText.copyWith(
                    color: _c.textSecondary,
                    fontSize: 12.sp,
                  ),
                  prefixIcon: Icon(
                    Icons.search,
                    color: _c.textGrey,
                    size: 18.w,
                  ),
                  filled: true,
                  fillColor: _c.textFieldBg,
                  contentPadding: EdgeInsets.symmetric(
                    horizontal: 12.w,
                    vertical: 12.h,
                  ),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10.r),
                    borderSide: BorderSide(color: _c.border),
                  ),
                ),
                onChanged: (value) {
                  filteredCountries.value =
                      controller.dropdownService.countries
                          .where(
                            (country) => (country.nationality ?? '')
                                .toLowerCase()
                                .contains(value.toLowerCase()),
                          )
                          .toList();
                },
              ),
              SizedBox(height: 16.h),
              Flexible(
                child: Obx(
                  () => ListView.builder(
                    shrinkWrap: true,
                    itemCount: filteredCountries.length,
                    itemBuilder: (context, index) {
                      final country = filteredCountries[index];
                      if ((country.nationality ?? '').isEmpty) {
                        return const SizedBox.shrink();
                      }
                      return ListTile(
                        leading: Text(
                          country.emoji ?? '',
                          style: AppTextStyles.bodyText.copyWith(
                            fontSize: 22.sp,
                          ),
                        ),
                        title: Text(
                          country.nationality ?? '',
                          style: AppTextStyles.bodyText.copyWith(
                            color: _c.textPrimary,
                            fontSize: 13.sp,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        onTap: () {
                          controller.formAnswers['nationality'] =
                              country.nationality ?? '';
                          Get.back();
                        },
                      );
                    },
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
    );
  }

  void _showStateOptions() {
    final TextEditingController searchController = TextEditingController();
    final RxList<StateModel> filteredStates = <StateModel>[].obs;

    filteredStates.value = List.from(controller.dropdownService.states);

    Get.bottomSheet(
      ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.of(context).size.height * 0.6,
        ),
        child: Container(
          decoration: BoxDecoration(
            color: _c.card,
            borderRadius: BorderRadius.vertical(top: Radius.circular(20.r)),
          ),
          padding: EdgeInsets.all(20.w),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 40.w,
                height: 4.h,
                decoration: BoxDecoration(
                  color: _c.border,
                  borderRadius: BorderRadius.circular(2.r),
                ),
              ),
              SizedBox(height: 16.h),
              Text(
                TranslationUtils.tr('edit_profile_select_state'),
                style: AppTextStyles.bodyText.copyWith(
                  fontSize: 16.sp,
                  fontWeight: FontWeight.bold,
                  color: _c.textPrimary,
                ),
              ),
              SizedBox(height: 16.h),
              TextField(
                controller: searchController,
                style: AppTextStyles.bodyText.copyWith(
                  color: _c.textPrimary,
                  fontSize: 13.sp,
                ),
                decoration: InputDecoration(
                  hintText: TranslationUtils.tr('edit_profile_search_states'),
                  hintStyle: AppTextStyles.bodyText.copyWith(
                    color: _c.textSecondary,
                    fontSize: 12.sp,
                  ),
                  prefixIcon: Icon(
                    Icons.search,
                    color: _c.textGrey,
                    size: 18.w,
                  ),
                  filled: true,
                  fillColor: _c.textFieldBg,
                  contentPadding: EdgeInsets.symmetric(
                    horizontal: 12.w,
                    vertical: 12.h,
                  ),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10.r),
                    borderSide: BorderSide(color: _c.border),
                  ),
                ),
                onChanged: (value) {
                  filteredStates.value =
                      controller.dropdownService.states
                          .where(
                            (state) => state.name.toLowerCase().contains(
                              value.toLowerCase(),
                            ),
                          )
                          .toList();
                },
              ),
              SizedBox(height: 16.h),
              Flexible(
                child: Obx(
                  () => ListView.builder(
                    shrinkWrap: true,
                    itemCount: filteredStates.length,
                    itemBuilder: (context, index) {
                      final state = filteredStates[index];
                      return ListTile(
                        title: Text(
                          state.name,
                          style: AppTextStyles.bodyText.copyWith(
                            color: _c.textPrimary,
                            fontSize: 13.sp,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        onTap: () {
                          controller.dropdownService.selectState(state);
                          Get.back();
                        },
                      );
                    },
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
    );
  }

  void _showCityOptions() {
    final TextEditingController searchController = TextEditingController();
    final RxList<CityModel> filteredCities = <CityModel>[].obs;

    filteredCities.value = List.from(controller.dropdownService.cities);

    Get.bottomSheet(
      ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.of(context).size.height * 0.6,
        ),
        child: Container(
          decoration: BoxDecoration(
            color: _c.card,
            borderRadius: BorderRadius.vertical(top: Radius.circular(20.r)),
          ),
          padding: EdgeInsets.all(20.w),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 40.w,
                height: 4.h,
                decoration: BoxDecoration(
                  color: _c.border,
                  borderRadius: BorderRadius.circular(2.r),
                ),
              ),
              SizedBox(height: 16.h),
              Text(
                TranslationUtils.tr('edit_profile_select_city'),
                style: AppTextStyles.bodyText.copyWith(
                  fontSize: 16.sp,
                  fontWeight: FontWeight.bold,
                  color: _c.textPrimary,
                ),
              ),
              SizedBox(height: 16.h),
              TextField(
                controller: searchController,
                style: AppTextStyles.bodyText.copyWith(
                  color: _c.textPrimary,
                  fontSize: 13.sp,
                ),
                decoration: InputDecoration(
                  hintText: TranslationUtils.tr('edit_profile_search_cities'),
                  hintStyle: AppTextStyles.bodyText.copyWith(
                    color: _c.textSecondary,
                    fontSize: 12.sp,
                  ),
                  prefixIcon: Icon(
                    Icons.search,
                    color: _c.textGrey,
                    size: 18.w,
                  ),
                  filled: true,
                  fillColor: _c.textFieldBg,
                  contentPadding: EdgeInsets.symmetric(
                    horizontal: 12.w,
                    vertical: 12.h,
                  ),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10.r),
                    borderSide: BorderSide(color: _c.border),
                  ),
                ),
                onChanged: (value) {
                  filteredCities.value =
                      controller.dropdownService.cities
                          .where(
                            (city) => city.name.toLowerCase().contains(
                              value.toLowerCase(),
                            ),
                          )
                          .toList();
                },
              ),
              SizedBox(height: 16.h),
              Flexible(
                child: Obx(
                  () => ListView.builder(
                    shrinkWrap: true,
                    itemCount: filteredCities.length,
                    itemBuilder: (context, index) {
                      final city = filteredCities[index];
                      return ListTile(
                        title: Text(
                          city.name,
                          style: AppTextStyles.bodyText.copyWith(
                            color: _c.textPrimary,
                            fontSize: 13.sp,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        onTap: () {
                          controller.dropdownService.selectCity(city);
                          Get.back();
                        },
                      );
                    },
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
    );
  }
}

/// Shown above the questionnaire when the admin rejected the last submission.
class _RegulationRejectedBanner extends StatelessWidget {
  final String notes;
  const _RegulationRejectedBanner({required this.notes});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      margin: EdgeInsets.only(bottom: 14.h),
      padding: EdgeInsets.all(12.w),
      decoration: BoxDecoration(
        color: AppColors.error.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(10.r),
        border: Border.all(color: AppColors.error.withValues(alpha: 0.4)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.error_outline, color: AppColors.error, size: 18.sp),
          SizedBox(width: 8.w),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  TranslationUtils.tr('compliance_form_rejected_title'),
                  style: AppTextStyles.bodyText.copyWith(
                    color: AppColors.error,
                    fontWeight: FontWeight.w600,
                    fontSize: 13.sp,
                  ),
                ),
                if (notes.trim().isNotEmpty) ...[
                  SizedBox(height: 4.h),
                  Text(
                    notes.trim(),
                    style: AppTextStyles.bodyText.copyWith(
                      color: KycColors.of(context).textPrimary,
                      fontSize: 12.sp,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Small coloured status under a stepper circle. Always takes the same height
/// so the connector lines stay level with the circles.
class _StepStatusLabel extends StatelessWidget {
  const _StepStatusLabel({required this.status});

  final KycStepStatus status;

  @override
  Widget build(BuildContext context) {
    final c = KycColors.of(context);
    final (String key, Color color) = switch (status) {
      KycStepStatus.notStarted => ('', c.textGrey),
      KycStepStatus.inProgress => ('kyc_step_in_progress', c.primary),
      KycStepStatus.inReview => ('kyc_step_in_review', AppColors.statusYellow),
      KycStepStatus.rejected => ('kyc_step_rejected', AppColors.statusRed),
      KycStepStatus.done => ('kyc_step_done', AppColors.statusGreen),
    };
    return SizedBox(
      height: 12.h,
      child:
          key.isEmpty
              ? null
              : Text(
                TranslationUtils.tr(key),
                maxLines: 1,
                style: AppTextStyles.bodyText.copyWith(
                  fontSize: 8.5.sp,
                  height: 1.3,
                  fontWeight: FontWeight.w700,
                  color: color,
                ),
              ),
    );
  }
}
