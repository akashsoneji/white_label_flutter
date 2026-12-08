import 'dart:io';
import 'package:get/get.dart';
import 'package:file_picker/file_picker.dart';
import 'package:crm_app/constants/api_const.dart';
import 'package:crm_app/core/network/api_client.dart';
import 'package:crm_app/core/network/api_response.dart';
import 'package:crm_app/screens/kyc/data/models/kyc_document_config.dart';
import 'package:crm_app/screens/kyc/data/models/shufti_kyc.dart';
import 'package:crm_app/models/settings_profile_model.dart' show UserDetails;
import 'package:crm_app/services/app_settings_service.dart';
import 'package:crm_app/services/language_service.dart';
import 'package:crm_app/services/secure_storage_service.dart';
import 'package:crm_app/widgets/custom_toast.dart';
import 'package:crm_app/widgets/mobile_verification_sheet.dart';
import 'package:crm_app/screens/auth/view_models/auth_controller.dart';
import 'package:crm_app/screens/kyc/data/repositories/kyc_repository.dart';
import 'package:crm_app/services/dropdown_service.dart';
import 'package:crm_app/models/dropdown_models.dart';
import 'package:crm_app/utils/file_compression_helper.dart';

/// Status label under a stepper circle.
enum KycStepStatus { notStarted, inProgress, inReview, rejected, done }

class ComplianceController extends GetxController {
  final KycRepository _repo = Get.find<KycRepository>();
  final ApiClient _api = Get.find<ApiClient>();
  final AuthController _authController = Get.find<AuthController>();

  // State Observables
  final RxBool isLoading = false.obs;
  final RxBool isSchemaLoading = false.obs;
  final RxBool isCheckingMobile = false.obs;
  final RxBool isMobileAvailable = true.obs;
  final RxString mobileError = ''.obs;

  /// `GET user/dashboard` → `stage_completion.mobile_verified`.
  final RxBool isMobileVerified = false.obs;

  // Wizard Routing State
  final RxInt currentStep = 0.obs; // 0 = Questionnaire, 1 = Documents Upload

  /// True until the opening step is worked out from the profile and KYC state.
  final RxBool isResolvingStep = true.obs;

  /// Shufti attempt shown on the documents step (KYC mode `shufti`).
  final Rxn<ShuftiVerification> shuftiVerification = Rxn<ShuftiVerification>();
  final RxBool isShuftiStarting = false.obs;
  final RxString shuftiError = ''.obs;

  // Dynamic Questionnaire State
  final RxList<dynamic> schemaFields = <dynamic>[].obs;

  /// From `GET user/regulation`: '', pending, approved or rejected, plus the
  /// admin's notes (shown when the form was rejected and must be re-filled).
  final RxString reviewStatus = ''.obs;
  final RxString reviewNotes = ''.obs;
  final RxMap<String, dynamic> formAnswers = <String, dynamic>{}.obs;

  // Selected Documents
  final Rx<File?> idProofFront = Rx<File?>(null);
  final Rx<File?> idProofBack = Rx<File?>(null);
  final Rx<File?> addressProofFront = Rx<File?>(null);
  final Rx<File?> addressProofBack = Rx<File?>(null);

  // Document options from `GET user/kyc` (admin toggles).
  static const KycDocumentConfig _emptyDocumentConfig = KycDocumentConfig(
    kycMode: 'manual',
    idProofOptions: [],
    addressProofOptions: [],
    requiredBackSides: [],
    documents: [],
    documentsSubmitted: false,
    hasRejectedDocuments: false,
  );
  final Rxn<KycDocumentConfig> documentConfig = Rxn<KycDocumentConfig>();
  final RxBool isDocumentConfigLoading = false.obs;
  final RxString documentConfigError = ''.obs;
  final Rxn<KycDocumentOption> selectedIdOption = Rxn<KycDocumentOption>();
  final Rxn<KycDocumentOption> selectedAddressOption = Rxn<KycDocumentOption>();

  /// Inline error per category (`id_proof` / `address_proof`).
  final RxMap<String, String> documentErrors = <String, String>{}.obs;

  late final DropdownService dropdownService;

  @override
  void onInit() {
    super.onInit();
    dropdownService = Get.put(DropdownService());

    // Bind listeners to sync DropdownService changes to formAnswers
    ever(dropdownService.selectedCountry, (CountryModel? country) {
      if (country != null) {
        formAnswers['country'] = country.id.toString();
        formAnswers['country_name'] = country.name ?? '';
        // Reset state/city
        formAnswers['state'] = '';
        formAnswers['state_name'] = '';
        formAnswers['city'] = '';
        formAnswers['city_name'] = '';
      } else {
        formAnswers['country'] = '';
        formAnswers['country_name'] = '';
      }
    });

    ever(dropdownService.selectedState, (StateModel? state) {
      if (state != null) {
        formAnswers['state'] = state.id.toString();
        formAnswers['state_name'] = state.name;
        // Reset city
        formAnswers['city'] = '';
        formAnswers['city_name'] = '';
      } else {
        formAnswers['state'] = '';
        formAnswers['state_name'] = '';
      }
    });

    ever(dropdownService.selectedCity, (CityModel? city) {
      if (city != null) {
        formAnswers['city'] = city.id.toString();
        formAnswers['city_name'] = city.name;
      } else {
        formAnswers['city'] = '';
        formAnswers['city_name'] = '';
      }
    });

    _prepopulateFromProfile();
    ever(currentStep, (_) => _startShuftiIfDue());
    resolvePendingStep();
  }

  /// The wizard is opened after login, on a cold start and from every KYC
  /// entry point, so it must reopen where the client left off. Step 1 opens
  /// while the compliance form is due or the profile is not saved yet; the
  /// documents step is only passed once the server says they were submitted.
  static int initialStepFor({
    required bool mustSubmitRegulation,
    required bool profileComplete,
    required KycDocumentConfig? config,
  }) {
    if (mustSubmitRegulation) return 0;
    if (config?.isKycComplete ?? false) return 3;
    if (config != null) {
      if (config.isShufti && config.shufti.isSubmitted) return 3;
      if (!config.isShufti &&
          config.documentsSubmitted &&
          !config.hasRejectedDocuments) {
        return 3;
      }
    }
    return profileComplete ? 1 : 0;
  }

  /// Status shown under each of the four stepper circles.
  static List<KycStepStatus> stepStatusesFor({
    required int currentStep,
    required bool mustSubmitRegulation,
    required bool regulationInReview,
    required bool profileComplete,
    required KycDocumentConfig? config,
  }) {
    // A step the client has reached but not yet submitted.
    KycStepStatus openOrIdle(int step) =>
        currentStep >= step
            ? KycStepStatus.inProgress
            : KycStepStatus.notStarted;

    final kycComplete = config?.isKycComplete ?? false;
    final isShufti = config?.isShufti ?? false;

    final bool submitted;
    final KycStepStatus documents;
    if (kycComplete) {
      submitted = true;
      documents = KycStepStatus.done;
    } else if (isShufti) {
      final shufti = config!.shufti;
      submitted = shufti.isSubmitted;
      documents =
          shufti.isDeclined
              ? KycStepStatus.rejected
              : shufti.isAccepted
              ? KycStepStatus.done
              : shufti.isSubmitted
              ? KycStepStatus.inReview
              : openOrIdle(1);
    } else if (config != null && config.isReupload) {
      submitted = false;
      documents = KycStepStatus.rejected;
    } else if (config != null && config.documentsSubmitted) {
      submitted = true;
      final allApproved =
          config.documents.isNotEmpty &&
          config.documents.every((d) => d.status == 'approved');
      documents = allApproved ? KycStepStatus.done : KycStepStatus.inReview;
    } else {
      submitted = false;
      documents = openOrIdle(1);
    }

    final KycStepStatus profile;
    if (mustSubmitRegulation) {
      profile = openOrIdle(0);
    } else if (regulationInReview) {
      profile = KycStepStatus.inReview;
    } else if (profileComplete || submitted || kycComplete) {
      profile = KycStepStatus.done;
    } else {
      profile = openOrIdle(0);
    }

    final review =
        submitted
            ? KycStepStatus.done
            // Shufti has no review step of its own.
            : isShufti
            ? KycStepStatus.notStarted
            : openOrIdle(2);

    final complete =
        kycComplete
            ? KycStepStatus.done
            : submitted
            ? KycStepStatus.inReview
            : KycStepStatus.notStarted;

    return [profile, documents, review, complete];
  }

  List<KycStepStatus> get stepStatuses {
    final user = _authController.profileData?.data.user;
    return stepStatusesFor(
      currentStep: currentStep.value,
      mustSubmitRegulation: mustSubmitRegulation,
      regulationInReview:
          (user?.regulationRequired ?? 0) == 1 &&
          (user?.regulationReviewStatus.toLowerCase() ?? '') == 'pending',
      profileComplete: user?.profileComplete ?? false,
      config: documentConfig.value,
    );
  }

  /// The compliance form is shown and submitted in step 1 only while due.
  bool get mustSubmitRegulation =>
      _authController.profileData?.data.user.mustSubmitRegulation ?? false;

  /// Step 1 can be (re)opened only while there is something to save there.
  bool get canEditProfile =>
      mustSubmitRegulation ||
      !(_authController.profileData?.data.user.profileComplete ?? false);

  Future<void> resolvePendingStep() async {
    try {
      isResolvingStep.value = true;
      final profileRequest = _authController.getProfile(forceRefresh: true);
      final mobileRequest = _fetchMobileVerified();
      await fetchDocumentConfig();
      final profile = await profileRequest;
      await mobileRequest;
      final user = profile?.data.user;
      if (user?.mustSubmitRegulation ?? false) await fetchRegulationSchema();
      currentStep.value = initialStepFor(
        mustSubmitRegulation: user?.mustSubmitRegulation ?? false,
        profileComplete: user?.profileComplete ?? false,
        config: documentConfig.value,
      );
    } catch (e) {
      print('ComplianceController: Error resolving the opening step: $e');
    } finally {
      isResolvingStep.value = false;
    }
  }

  /// `GET user/dashboard` → `stage_completion.mobile_verified`.
  Future<void> _fetchMobileVerified() async {
    try {
      final token = await SecureStorageService.getAuthToken();
      if (token == null || token.isEmpty) return;
      final response = await _api.get(
        endpoint: ApiConstants.dashboard,
        token: token,
      );
      final body = response.data;
      final data = body is Map ? body['data'] : null;
      final stages = data is Map ? data['stage_completion'] : null;
      final verified = stages is Map ? stages['mobile_verified'] : null;
      isMobileVerified.value = const {
        'true',
        '1',
      }.contains(verified?.toString().toLowerCase());
    } catch (e) {
      print('ComplianceController: Error reading mobile verification: $e');
    }
  }

  /// Mobile OTP before the profile is sent: skipped once the number is
  /// verified or when the broker does not require it for KYC.
  Future<bool> _ensureMobileForKyc() async {
    if (isMobileVerified.value) return true;
    final required =
        Get.isRegistered<AppSettingsService>() &&
        Get.find<AppSettingsService>().kycRequiresMobileVerified;
    if (!required) return true;
    final verified = await ensureMobileVerified();
    if (verified) isMobileVerified.value = true;
    return verified;
  }

  /// A pending Shufti check is (re)opened as soon as the documents step shows;
  /// a declined one waits for the client to press "Try again".
  void _startShuftiIfDue() {
    final config = documentConfig.value;
    if (currentStep.value != 1 || config == null || !config.isShufti) return;
    if (shuftiVerification.value != null || isShuftiStarting.value) return;
    if (!config.shufti.canStart || config.shufti.isDeclined) return;
    startShufti();
  }

  Future<void> startShufti() async {
    try {
      isShuftiStarting.value = true;
      shuftiError.value = '';
      final token = await SecureStorageService.getAuthToken();
      if (token == null || token.isEmpty) return;

      final response = await _repo.startShuftiVerification(token: token);
      final verification =
          response.success
              ? ShuftiVerification.fromResponse(response.data)
              : null;
      if (verification == null || verification.verificationUrl.isEmpty) {
        shuftiError.value =
            (!response.success && (response.message ?? '').isNotEmpty)
                ? response.message!
                : TranslationUtils.tr('kyc_shufti_start_failed');
        return;
      }
      shuftiVerification.value = verification;
    } catch (e) {
      print('ComplianceController: Error starting Shufti: $e');
      shuftiError.value = TranslationUtils.tr('kyc_shufti_start_failed');
    } finally {
      isShuftiStarting.value = false;
    }
  }

  /// "I have finished": moves to the last step once Shufti has the result,
  /// otherwise says what is still missing.
  Future<void> confirmShuftiFinished() async {
    try {
      isLoading.value = true;
      final token = await SecureStorageService.getAuthToken();
      if (token == null || token.isEmpty) return;

      final response = await _repo.getShuftiStatus(token: token);
      final verification =
          response.success
              ? ShuftiVerification.fromResponse(response.data)
              : null;
      await fetchDocumentConfig();
      final state = documentConfig.value?.shufti ?? KycShuftiState.none;

      switch (shuftiOutcomeOf(verification, state)) {
        case ShuftiOutcome.submitted:
          currentStep.value = 3;
        case ShuftiOutcome.declined:
          // Drops the finished page so the declined notice and retry show.
          shuftiVerification.value = null;
          shuftiError.value = '';
        case ShuftiOutcome.notFinished:
          CustomToastService.showWarning(
            message: TranslationUtils.tr('kyc_shufti_not_finished'),
          );
      }
    } catch (e) {
      print('ComplianceController: Error checking Shufti status: $e');
      CustomToastService.showError(
        message: TranslationUtils.tr('kyc_shufti_status_failed'),
      );
    } finally {
      isLoading.value = false;
    }
  }

  /// The server keeps a saved country and ignores changes, so it can't be
  /// edited once set (otherwise state/city would not match it).
  bool get isCountryLocked =>
      (_authController.profileData?.data.user.userDetails.country ?? 0) > 0;

  Future<void> _prepopulateFromProfile() async {
    final profile = _authController.profileData;
    if (profile != null) {
      final user = profile.data.user;
      final details = user.userDetails;

      // Basic Profile Info
      formAnswers['email'] = user.email;
      formAnswers['mobile'] = user.mobile;
      formAnswers['first_name'] = user.firstName;
      formAnswers['last_name'] = user.lastName;
      // The server accepts only these titles; an older saved value falls back.
      formAnswers['title'] =
          const ['Mr', 'Mrs', 'Ms', 'Dr'].contains(details.title)
              ? details.title
              : 'Mr';
      formAnswers['gender'] =
          details.gender.isNotEmpty ? details.gender : 'male';
      formAnswers['dob'] = details.dob.toIso8601String().split('T')[0];

      // Residential Address
      formAnswers['country'] = details.country.toString();
      formAnswers['country_name'] = details.country_name;
      formAnswers['nationality'] = details.nationality;
      formAnswers['state'] = details.state.toString();
      formAnswers['state_name'] = details.state_name;
      formAnswers['city'] = details.city.toString();
      formAnswers['city_name'] = details.city_name;
      formAnswers['address_1'] = details.address1;
      formAnswers['address_2'] = details.address2;
      formAnswers['postcode'] = details.postcode;

      // Questionnaire Options defaults
      formAnswers['us_resident'] = 'no';
      formAnswers['multiple_citizenship'] = 'no';
      formAnswers['employment_type'] = 'employed';
      formAnswers['industry'] = 'banking_and_financial_services';
      formAnswers['annual_basic_salary'] = '15000_50000';
      formAnswers['additional_income'] = 'none';
      formAnswers['estimated_total_annual_income'] = 'lt_25000';
      formAnswers['expected_deposit_12m'] = 'lt_5000';
      formAnswers['source_of_funds'] = 'salary';
      formAnswers['origin_of_wealth'] = 'employment_income';
      formAnswers['multi_jurisdiction_tax'] = 'no';
      formAnswers['tax_residence_country'] =
          details.country_name.isNotEmpty ? details.country_name : '';
      formAnswers['tin'] = details.taxIdentificationNumber;
      formAnswers['tin_missing_reason'] = 'not_required';

      // Sync dropdown service selected values
      try {
        if (details.country != 0) {
          if (dropdownService.countries.isEmpty) {
            await dropdownService.loadCountries();
          }
          final country = dropdownService.countries.firstWhereOrNull(
            (c) => c.id == details.country,
          );
          if (country != null) {
            dropdownService.selectedCountry.value = country;
            // Always load states for the pre-selected country so dropdown works
            await dropdownService.loadStates(country.id!);

            // Re-apply formAnswers since the `ever` listener might have wiped them
            formAnswers['state'] =
                details.state != 0 ? details.state.toString() : '';
            formAnswers['state_name'] = details.state_name;
            formAnswers['city'] =
                details.city != 0 ? details.city.toString() : '';
            formAnswers['city_name'] = details.city_name;

            if (details.state != 0) {
              final state = dropdownService.states.firstWhereOrNull(
                (s) => s.id == details.state,
              );
              if (state != null) {
                dropdownService.selectedState.value = state;
                // Always load cities for the pre-selected state so dropdown works
                await dropdownService.loadCities(state.id!);

                // Re-apply city formAnswers since `ever` listener on state might wipe them
                formAnswers['city'] =
                    details.city != 0 ? details.city.toString() : '';
                formAnswers['city_name'] = details.city_name;

                if (details.city != 0) {
                  final city = dropdownService.cities.firstWhereOrNull(
                    (c) => c.id == details.city,
                  );
                  if (city != null) {
                    dropdownService.selectedCity.value = city;
                  }
                }
              }
            }
          }
        }
      } catch (e) {
        print('ComplianceController: Error syncing dropdown service items: $e');
      }
    }
  }

  // Fetch Regulation Dynamic Questionnaire Schema
  Future<void> fetchRegulationSchema() async {
    try {
      isSchemaLoading.value = true;
      final token = await SecureStorageService.getAuthToken();
      if (token == null || token.isEmpty) return;

      final response = await _repo.getRegulationSchema(token: token);
      if (response.success && response.data != null) {
        final data = response.data['data'];
        final schema = data?['schema'];
        if (schema is List) {
          schemaFields.assignAll(schema);
        }
        reviewStatus.value = (data?['review_status'] ?? '').toString();
        reviewNotes.value = (data?['review_notes'] ?? '').toString();
      } else {
        print('ComplianceController: Dynamic schema fetch failed');
      }
    } catch (e) {
      print('ComplianceController: Error fetching schema: $e');
    } finally {
      isSchemaLoading.value = false;
    }
  }

  // Check Mobile Number Availability
  Future<void> checkMobileAvailability(
    String mobile,
    String countryCode,
  ) async {
    if (mobile.isEmpty) return;
    try {
      isCheckingMobile.value = true;
      mobileError.value = '';
      final token = await SecureStorageService.getAuthToken();

      final response = await _api.post(
        endpoint: ApiConstants.checkMobile,
        token: token,
        data: {'mobile': mobile, 'country_code': countryCode},
      );

      if (response.success) {
        isMobileAvailable.value = true;
      } else {
        isMobileAvailable.value = false;
        mobileError.value =
            response.message ??
            TranslationUtils.tr(
              'compliance_controller_mobile_number_is_already_registered_or',
            );
      }
    } catch (e) {
      print('ComplianceController: Error checking mobile number: $e');
    } finally {
      isCheckingMobile.value = false;
    }
  }

  // Dynamic conditional visibility resolver
  bool isFieldVisible(Map<String, dynamic> field) {
    final visibleWhen = field['visible_when'];
    if (visibleWhen == null || visibleWhen == '' || visibleWhen is! Map) {
      return true;
    }

    final String? dependsOn = visibleWhen['field_key'];
    final String? op = visibleWhen['op'];
    final dynamic expectedValue = visibleWhen['value'];

    if (dependsOn == null || dependsOn.isEmpty) return true;

    final currentValue = formAnswers[dependsOn];
    if (op == 'equals') {
      return currentValue?.toString().toLowerCase() ==
          expectedValue?.toString().toLowerCase();
    }

    return true;
  }

  /// Step 1 "Continue" (manual and Shufti):
  /// 1. mobile OTP, only while the number is not verified;
  /// 2. `POST user/kyc/profile` saves the profile (JSON);
  /// 3. `POST user/regulation`, only while the compliance form is due.
  ///
  /// `submit-unified` is not called here: [submitDocuments] sends it from the
  /// review step with these same answers, the files and `profile_complete=1`.
  Future<bool> submitProfileStep() async {
    final formDue = mustSubmitRegulation;
    if (formDue && !_validateRegulationForm()) return false;

    final token = await SecureStorageService.getAuthToken();
    if (token == null || token.isEmpty) {
      CustomToastService.showError(
        message: TranslationUtils.tr(
          'compliance_controller_session_expired_please_log_in_again',
        ),
      );
      return false;
    }
    final details = _authController.profileData?.data.user.userDetails;
    if (details == null) {
      CustomToastService.showError(
        message: TranslationUtils.tr(
          'compliance_controller_profile_data_missing',
        ),
      );
      return false;
    }

    if (!await _ensureMobileForKyc()) return false;

    try {
      isLoading.value = true;

      final response = await _repo.updateKycProfile(
        token: token,
        payload: _kycProfilePayload(details),
      );
      if (!response.success) {
        await _handleProfileSubmitError(response);
        return false;
      }
      final saved = response.data is Map ? response.data['data'] : null;
      final locked = saved is Map && saved['profile_locked'] == true;

      if (formDue) {
        final regulation = await _repo.submitRegulationDetails(
          token: token,
          payload: _regulationPayload(),
        );
        if (!regulation.success) {
          CustomToastService.showError(
            message:
                regulation.message ??
                TranslationUtils.tr(
                  'compliance_controller_failed_to_submit_questionnaire',
                ),
          );
          return false;
        }
      }

      // profile_locked: the profile is already approved and nothing was saved.
      if (locked) {
        CustomToastService.showInfo(
          message: response.message ?? TranslationUtils.tr('kyc_profile_saved'),
        );
      } else {
        CustomToastService.showSuccess(
          message: TranslationUtils.tr('kyc_profile_saved'),
        );
      }
      // forceRefresh: this read must see profile_complete / regulation_submitted
      // as just saved, not the cached pre-submit profile.
      await _authController.getProfile(forceRefresh: true);
      await fetchDocumentConfig();
      currentStep.value = 1;
      return true;
    } catch (e) {
      print('ComplianceController: Error submitting the profile step: $e');
      CustomToastService.showError(
        message: TranslationUtils.tr(
          'compliance_controller_failed_to_update_profile_details',
        ),
      );
      return false;
    } finally {
      isLoading.value = false;
    }
  }

  bool _validateRegulationForm() {
    for (final f in schemaFields) {
      if (f is! Map<String, dynamic>) continue;
      if (f['is_required'] != true || !isFieldVisible(f)) continue;
      final val = formAnswers[f['field_key']?.toString() ?? ''];
      if (val == null || val.toString().trim().isEmpty) {
        CustomToastService.showWarning(
          message:
              '${TranslationUtils.tr('compliance_controller_please_complete_all_required_fields')}: ${f['label']}',
        );
        return false;
      }
    }
    return true;
  }

  /// 403 = the server still wants the compliance form. `/kyc/profile`
  /// validation errors come as `status:false` with `data={field:[msgs]}`
  /// (HTTP 200) or as Laravel `errors`. All keep the client on step 1.
  Future<void> _handleProfileSubmitError(ApiResponse response) async {
    if (response.statusCode == 403) {
      CustomToastService.showError(
        message:
            response.message ??
            TranslationUtils.tr(
              'compliance_controller_failed_to_submit_questionnaire',
            ),
      );
      final profile = await _authController.getProfile(forceRefresh: true);
      if (profile?.data.user.mustSubmitRegulation ?? false) {
        await fetchRegulationSchema();
      }
      return;
    }
    final body = response.data;
    final errors =
        body is Map && body['errors'] is Map ? body['errors'] as Map : body;
    final messages =
        errors is Map
            ? errors.values
                .expand((v) => v is List ? v : [v])
                .map((e) => e.toString())
                .where((e) => e.isNotEmpty)
                .toList()
            : const <String>[];
    CustomToastService.showError(
      message:
          messages.isNotEmpty
              ? messages.join('\n')
              : (response.message ??
                  TranslationUtils.tr(
                    'compliance_controller_failed_to_update_profile_details',
                  )),
    );
  }

  /// JSON body of `POST user/kyc/profile`.
  Map<String, dynamic> _kycProfilePayload(UserDetails details) => {
    'first_name': formAnswers['first_name'] ?? '',
    'last_name': formAnswers['last_name'] ?? '',
    'mobile': formAnswers['mobile'] ?? '',
    'title': formAnswers['title'] ?? details.title,
    'gender': formAnswers['gender'] ?? details.gender,
    'dob': formAnswers['dob'] ?? details.dob.toIso8601String().split('T')[0],
    'nationality': formAnswers['nationality'] ?? details.nationality,
    'country': _idOrOthers(formAnswers['country'] ?? details.country),
    'state': _idOrOthers(formAnswers['state'] ?? details.state),
    'city': _idOrOthers(formAnswers['city'] ?? details.city),
    'address_1': formAnswers['address_1'] ?? details.address1,
    'address_2': formAnswers['address_2'] ?? '',
    'postcode': formAnswers['postcode'] ?? '',
  };

  /// Profile fields accepted by `POST user/kyc/submit-unified`.
  Map<String, dynamic> _profileFields(UserDetails details) => {
    'title': formAnswers['title'] ?? details.title,
    'gender': formAnswers['gender'] ?? details.gender,
    'date_of_birth':
        formAnswers['dob'] ?? details.dob.toIso8601String().split('T')[0],
    'country': _idOrOthers(formAnswers['country'] ?? details.country),
    'state': _idOrOthers(formAnswers['state'] ?? details.state),
    'city': _idOrOthers(formAnswers['city'] ?? details.city),
    'address_line1': formAnswers['address_1'] ?? details.address1,
    'address_line2': formAnswers['address_2'] ?? '',
    'postcode': formAnswers['postcode'] ?? '',
    'nationality': formAnswers['nationality'] ?? details.nationality,
  };

  /// `POST user/regulation` body, unchanged from the previous form submit.
  Map<String, dynamic> _regulationPayload() {
    final snapshot = {
      'title': formAnswers['title'] ?? 'Mr',
      'gender': formAnswers['gender'] ?? 'male',
      'full_name':
          '${formAnswers['first_name'] ?? ''} ${formAnswers['last_name'] ?? ''}'
              .trim(),
      'date_of_birth': formAnswers['dob'] ?? '',
      'nationality': formAnswers['nationality'] ?? 'United Arab Emirates',
      'email': formAnswers['email'] ?? '',
      'mobile': formAnswers['mobile'] ?? '',
      'address_line1': formAnswers['address_1'] ?? 'N/A',
      'address_line2': formAnswers['address_2'] ?? '',
      'postcode': formAnswers['postcode'] ?? '',
      'country_id': formAnswers['country'] ?? '',
      'state_id': formAnswers['state'] ?? '',
      'city_id': formAnswers['city'] ?? '',
      'country_name': formAnswers['country_name'] ?? '',
      'state_name': formAnswers['state_name'] ?? '',
      'city_name': formAnswers['city_name'] ?? '',
    };

    // 3. Construct API POST body
    final payload = Map<String, dynamic>.from(formAnswers);
    payload['profile_snapshot'] = snapshot;
    payload['purpose'] = '';
    payload['purpose_other'] = '';
    payload['place_of_birth'] = '';
    payload['previous_citizenship'] = {'has': false, 'country': ''};
    payload['dual_nationality'] = {'has': false, 'country': ''};
    payload['id_number'] = '';
    payload['id_issue_date'] = '';
    payload['id_expiry_date'] = '';
    payload['office_phone'] = '';
    payload['profession'] = '';
    payload['profession_other'] = '';
    payload['employer'] = {'name': '', 'industry': '', 'job_title': ''};
    payload['trading_experience'] = {'has': false, 'years': 'lt_1'};
    payload['expected_amount_traded'] = '';
    payload['pep'] = {'is_pep': false, 'type': 'pep'};
    payload['hnwi'] = {'is_hnwi': false, 'band': 'lt_500k'};
    payload['fatca'] = {
      'us_citizen': formAnswers['us_resident'] == 'yes',
      'tax_in_us': formAnswers['us_resident'] == 'yes',
      'has_tin':
          formAnswers['tin'] != null &&
          formAnswers['tin'].toString().isNotEmpty,
      'tin': formAnswers['tin'] ?? '',
      'tax_residence_country': formAnswers['tax_residence_country'] ?? '',
      'tin_not_applicable_reason': formAnswers['tin_missing_reason'] ?? '',
    };
    payload['deposit_method'] = '';
    payload['hear_about_us'] = '';
    payload['declarations'] = {'not_illegal': true};
    payload['acknowledgement'] = {'read_docs': true, 'info_true': true};
    return payload;
  }

  /// Loads `GET user/kyc`: admin document options, the default-flow back-side
  /// rule, kyc_mode and already submitted sides (for re-upload after reject).
  Future<void> fetchDocumentConfig() async {
    try {
      isDocumentConfigLoading.value = true;
      documentConfigError.value = '';
      final token = await SecureStorageService.getAuthToken();
      if (token == null || token.isEmpty) return;

      final response = await _repo.getKycStatus(token: token);
      final body = response.data;
      if (!response.success || body is! Map<String, dynamic>) {
        documentConfigError.value =
            response.message ??
            TranslationUtils.tr('kyc_doc_options_load_failed');
        return;
      }

      final config = KycDocumentConfig.fromKycResponse(body);
      documentConfig.value = config;
      selectedIdOption.value = config.resolvePick(
        kycIdProof,
        selectedIdOption.value,
      );
      selectedAddressOption.value = config.resolvePick(
        kycAddressProof,
        selectedAddressOption.value,
      );
      _clearHiddenSides(config);
    } catch (e) {
      print('ComplianceController: Error fetching KYC document options: $e');
      documentConfigError.value = TranslationUtils.tr(
        'kyc_doc_options_load_failed',
      );
    } finally {
      isDocumentConfigLoading.value = false;
    }
  }

  KycDocumentConfig get effectiveDocumentConfig =>
      documentConfig.value ?? _emptyDocumentConfig;

  KycDocumentOption? pickedOptionFor(String category) =>
      category == kycIdProof
          ? selectedIdOption.value
          : selectedAddressOption.value;

  void selectDocumentOption(String category, KycDocumentOption? option) {
    if (category == kycIdProof) {
      selectedIdOption.value = option;
    } else {
      selectedAddressOption.value = option;
    }
    documentErrors.remove(category);
    _clearHiddenSides(effectiveDocumentConfig);
  }

  /// Upload key used by [pickDocument] / [clearDocument] and the multipart body.
  static String uploadKeyFor(String category, String side) =>
      '${category == kycIdProof ? 'identity' : 'address'}_$side';

  Rx<File?> fileFor(String category, String side) {
    if (category == kycIdProof) {
      return side == kycSideFront ? idProofFront : idProofBack;
    }
    return side == kycSideFront ? addressProofFront : addressProofBack;
  }

  /// Whether the client may pick a document type for [category] now: always
  /// on a first submit, and on a re-upload only where a side was rejected.
  bool canChooseOption(String category) {
    final config = effectiveDocumentConfig;
    if (config.optionsFor(category).isEmpty) return false;
    if (!config.isReupload) return true;
    return [
      kycSideFront,
      kycSideBack,
    ].any((side) => config.documentFor(category, side)?.isRejected ?? false);
  }

  /// On a re-upload the client picked a different document type than the
  /// submitted one, so every side of the new type has to be uploaded.
  bool optionChangedOnReupload(String category) {
    final config = effectiveDocumentConfig;
    final picked = pickedOptionFor(category);
    return config.isReupload &&
        picked != null &&
        picked.id != config.previouslyPickedOption(category)?.id;
  }

  /// Whether the client has to (or may) attach a file for this side now.
  bool sideAcceptsUpload(String category, String side) {
    final config = effectiveDocumentConfig;
    if (config.isReupload && !optionChangedOnReupload(category)) {
      return config.documentFor(category, side)?.isRejected ?? false;
    }
    return config.isSideVisible(category, side, pickedOptionFor(category));
  }

  bool isSideRequired(String category, String side) {
    final config = effectiveDocumentConfig;
    if (config.isReupload && !optionChangedOnReupload(category)) {
      return sideAcceptsUpload(category, side);
    }
    return config.isSideRequired(category, side, pickedOptionFor(category));
  }

  /// Enables "Continue to review": a document type is picked (when the admin
  /// lists them) and every side due now has a file. On a re-upload only the
  /// rejected sides are due.
  bool get hasRequiredDocuments {
    final config = effectiveDocumentConfig;
    for (final category in const [kycIdProof, kycAddressProof]) {
      if (!config.isReupload &&
          config.optionsFor(category).isNotEmpty &&
          pickedOptionFor(category) == null) {
        return false;
      }
      for (final side in const [kycSideFront, kycSideBack]) {
        if (isSideRequired(category, side) &&
            fileFor(category, side).value == null) {
          return false;
        }
      }
    }
    return true;
  }

  void _clearHiddenSides(KycDocumentConfig config) {
    for (final category in const [kycIdProof, kycAddressProof]) {
      for (final side in const [kycSideFront, kycSideBack]) {
        if (!sideAcceptsUpload(category, side))
          fileFor(category, side).value = null;
      }
    }
  }

  String _categoryTitle(String category) =>
      category == kycIdProof
          ? TranslationUtils.tr('unified_compliance_wizard_identity_document')
          : TranslationUtils.tr('kyc_address_proof');

  String _sideRequiredMessage(String documentName, String side) {
    final sideLabel = TranslationUtils.tr(
      side == kycSideFront ? 'kyc_doc_side_front' : 'kyc_doc_side_back',
    );
    return TranslationUtils.tr(
      'kyc_doc_side_required',
    ).replaceAll('{document}', documentName).replaceAll('{side}', sideLabel);
  }

  /// Mirrors the server's 422 rules so most errors are caught before upload.
  /// Sets an inline error per category and returns the first message.
  String? _validateDocuments(KycDocumentConfig config) {
    documentErrors.clear();
    for (final category in const [kycIdProof, kycAddressProof]) {
      final picked = pickedOptionFor(category);
      if (!config.isReupload &&
          config.optionsFor(category).isNotEmpty &&
          picked == null) {
        documentErrors[category] = TranslationUtils.tr(
          category == kycIdProof
              ? 'kyc_doc_select_identity_option'
              : 'kyc_doc_select_address_option',
        );
        continue;
      }
      for (final side in const [kycSideFront, kycSideBack]) {
        if (!isSideRequired(category, side) ||
            fileFor(category, side).value != null) {
          continue;
        }
        final submittedName =
            config.documentFor(category, side)?.documentOptionName ?? '';
        final name =
            picked?.name ??
            (submittedName.isNotEmpty
                ? submittedName
                : _categoryTitle(category));
        documentErrors[category] = _sideRequiredMessage(name, side);
        break;
      }
    }
    return documentErrors.isEmpty ? null : documentErrors.values.first;
  }

  File? _fileToSend(KycDocumentConfig config, String category, String side) =>
      sideAcceptsUpload(category, side) ? fileFor(category, side).value : null;

  static String _idOrOthers(Object? value) {
    final text = value?.toString().trim() ?? '';
    return text.isEmpty ? '0' : text;
  }

  // Upload Documents (Step 2 - Unified KYC)
  Future<bool> submitDocuments() async {
    final config = effectiveDocumentConfig;
    if (config.isProviderMode) {
      CustomToastService.showWarning(
        message: TranslationUtils.tr('kyc_doc_provider_mode'),
      );
      return false;
    }
    final validationError = _validateDocuments(config);
    if (validationError != null) {
      CustomToastService.showWarning(message: validationError);
      return false;
    }

    try {
      isLoading.value = true;
      final token = await SecureStorageService.getAuthToken();
      if (token == null) {
        CustomToastService.showError(
          message: TranslationUtils.tr(
            'compliance_controller_session_expired_please_log_in_again',
          ),
        );
        isLoading.value = false;
        return false;
      }

      final profile = _authController.profileData;
      if (profile == null) {
        CustomToastService.showError(
          message: TranslationUtils.tr(
            'compliance_controller_profile_data_missing',
          ),
        );
        isLoading.value = false;
        return false;
      }

      final details = profile.data.user.userDetails;
      final idOption = selectedIdOption.value;
      final addressOption = selectedAddressOption.value;

      // Re-upload: the server remembers the earlier pick and profile, so only
      // the flags, any changed document type and the due side(s) are sent.
      final Map<String, dynamic> fields =
          config.isReupload
              ? {
                'is_reupload': '1',
                'profile_complete': '1',
                if (optionChangedOnReupload(kycIdProof))
                  'id_proof_option': idOption!.id,
                if (optionChangedOnReupload(kycAddressProof))
                  'address_proof_option': addressOption!.id,
              }
              : {
                ..._profileFields(details),
                'profile_complete': '1',
                if (config.idProofOptions.isNotEmpty && idOption != null)
                  'id_proof_option': idOption.id,
                if (config.addressProofOptions.isNotEmpty &&
                    addressOption != null)
                  'address_proof_option': addressOption.id,
              };

      final response = await _repo.submitUnifiedKyc(
        token: token,
        fields: fields,
        identityFront: _fileToSend(config, kycIdProof, kycSideFront),
        identityBack: _fileToSend(config, kycIdProof, kycSideBack),
        addressFront: _fileToSend(config, kycAddressProof, kycSideFront),
        addressBack: _fileToSend(config, kycAddressProof, kycSideBack),
      );

      if (response.success) {
        CustomToastService.showSuccess(
          message: TranslationUtils.tr(
            'compliance_controller_kyc_documents_submitted_successfully',
          ),
        );

        // Refresh profile settings locally so that documents_submitted becomes true
        await _authController.getProfile(forceRefresh: true);
        await fetchDocumentConfig();

        return true;
      }
      _handleSubmitError(response);
      return false;
    } catch (e) {
      print('ComplianceController: Error submitting documents: $e');
      CustomToastService.showError(message: 'KYC submission error: $e');
      return false;
    } finally {
      isLoading.value = false;
    }
  }

  static const Set<String> _profileFieldKeys = {
    'title',
    'gender',
    'date_of_birth',
    'country',
    'state',
    'city',
    'address_line1',
    'address_line2',
    'postcode',
    'nationality',
  };

  void _handleSubmitError(ApiResponse response) {
    final body = response.data;
    final fieldErrors =
        body is Map && body['errors'] is Map ? body['errors'] as Map : null;

    // Laravel validation shape: a profile field is missing or invalid, so send
    // the client back to the profile step with every message listed.
    if (fieldErrors != null && fieldErrors.isNotEmpty) {
      final messages =
          fieldErrors.values
              .expand((v) => v is List ? v : [v])
              .map((e) => e.toString())
              .where((e) => e.isNotEmpty)
              .toList();
      CustomToastService.showError(
        message:
            messages.isNotEmpty
                ? messages.join('\n')
                : (response.message ?? ''),
      );
      if (fieldErrors.keys.any(
        (k) => _profileFieldKeys.contains(k.toString()),
      )) {
        currentStep.value = 0;
      }
      return;
    }

    CustomToastService.showError(
      message:
          response.message ??
          TranslationUtils.tr(
            'compliance_controller_kyc_document_submission_failed',
          ),
    );
    // Document-rule 422s (no option picked, option removed by the admin, a
    // required side missing): re-read GET kyc so a removed option drops out of
    // the dropdown and the required sides are recalculated.
    if (body is Map) fetchDocumentConfig();
  }

  // Picking Files
  static const int maxDocumentBytes = 2 * 1024 * 1024;

  Future<void> pickDocument(String documentType) async {
    try {
      final result = await FilePicker.pickFile(
        type: FileType.custom,
        allowedExtensions: ['pdf', 'jpg', 'jpeg', 'png'],
      );

      if (result != null && result.path != null) {
        var file = File(result.path!);
        if (!file.path.toLowerCase().endsWith('.pdf')) {
          file = await FileCompressionHelper.compressImageToLimit(
            file,
            maxDocumentBytes,
          );
        }
        if (await file.length() > maxDocumentBytes) {
          CustomToastService.showError(
            message: TranslationUtils.tr(
              'compliance_controller_file_size_exceeds_maximum_limit_of',
            ),
          );
          return;
        }

        switch (documentType) {
          case 'identity_front':
            idProofFront.value = file;
            break;
          case 'identity_back':
            idProofBack.value = file;
            break;
          case 'address_front':
            addressProofFront.value = file;
            break;
          case 'address_back':
            addressProofBack.value = file;
            break;
        }
      }
    } catch (e) {
      print('ComplianceController: Error picking file: $e');
      CustomToastService.showError(message: 'Failed to pick document: $e');
    }
  }

  // Clear selections
  void clearDocument(String documentType) {
    switch (documentType) {
      case 'identity_front':
        idProofFront.value = null;
        break;
      case 'identity_back':
        idProofBack.value = null;
        break;
      case 'address_front':
        addressProofFront.value = null;
        break;
      case 'address_back':
        addressProofBack.value = null;
        break;
    }
  }

  // Returns formatted size string
  String getUploadedSizeSummary() {
    int totalBytes = 0;
    if (idProofFront.value != null)
      totalBytes += idProofFront.value!.lengthSync();
    if (idProofBack.value != null)
      totalBytes += idProofBack.value!.lengthSync();
    if (addressProofFront.value != null)
      totalBytes += addressProofFront.value!.lengthSync();
    if (addressProofBack.value != null)
      totalBytes += addressProofBack.value!.lengthSync();

    if (totalBytes <= 0) return '0 Bytes';
    if (totalBytes < 1024) return '$totalBytes Bytes';
    if (totalBytes < 1024 * 1024)
      return '${(totalBytes / 1024).toStringAsFixed(1)} KB';
    return '${(totalBytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }

  int getRequiredCount() {
    int count = 0;
    if (idProofFront.value != null) count++;
    if (addressProofFront.value != null) count++;
    return count;
  }

  int getOptionalCount() {
    int count = 0;
    if (idProofBack.value != null) count++;
    if (addressProofBack.value != null) count++;
    return count;
  }
}
