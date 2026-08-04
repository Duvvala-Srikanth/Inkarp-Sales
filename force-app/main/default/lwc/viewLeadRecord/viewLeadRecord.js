import { LightningElement, api, wire } from 'lwc';
import { ShowToastEvent } from 'lightning/platformShowToastEvent';
import { getRecord } from 'lightning/uiRecordApi';
import { getLayout } from 'lightning/uiLayoutApi';
import { getPicklistValues } from 'lightning/uiObjectInfoApi';
import SUB_INDUSTRY_FIELD from '@salesforce/schema/Lead.Sub_Industry__c';
import { PATH_DEFINITIONS } from 'c/leadStatusPathFieldMapper';
import getStdCodeByCityName from '@salesforce/apex/StdCodeMappingUtil.getStdCodeByCityName';
import saveSelections from '@salesforce/apex/LeadVendorLookupController.saveSelections';
import {
    APPLICATION_SCOPE,
    MessageContext,
    subscribe,
    unsubscribe
} from 'lightning/messageService';
import LEAD_STAGE_RULES_CHANNEL from '@salesforce/messageChannel/LeadStageRules__c';

const BASE_RECORD_FIELDS = [
    'Lead.Status',
    'Lead.City',
    'Lead.Place_of_Supply__c',
    'Lead.Phone',
    'Lead.MobilePhone',
    'Lead.STD_Code__c',
    'Lead.Related_Vendors__c'
];
const FIELD_ALIASES = {
    Street: ['Address'],
    Address: ['Street']
};
const INDIA_COUNTRY_CODE = '91';
const STAGE_DEPENDENT_FIELDS = buildStageDependentFieldSet();

export default class ViewLeadRecord extends LightningElement {
    @api recordId;
    @api objectApiName = 'Lead';

    recordTypeId;
    requiredFields = [];
    currentStatus = '';
    statusHint = '';
    layoutSections = [];

    isEditMode = false;
    isLoading = false;
    stageValidationActive = false;
    shouldValidateStageFields = false;

    recordFieldValues = {};
    currentRelatedVendorsValue = null;

    placeOfSupplyValue = '';
    notListedCity = '';

    get showNotListedInput() {
        return this.placeOfSupplyValue === 'Not Listed';
    }

    handlePlaceOfSupplyChangeIfApplicable(event) {
        if (event?.target?.fieldName !== 'Place_of_Supply__c') {
            return;
        }
        const newVal = event?.detail?.value || event?.target?.value || '';
        this.placeOfSupplyValue = newVal;
        if (newVal !== 'Not Listed') {
            this.notListedCity = '';
        }
    }

    handleNotListedCityChange(event) {
        this.notListedCity = event?.detail?.value || event?.target?.value || '';
    }
    pendingSelections = [];
    hasSelectionChanges = false;
    hasReceivedInitialSelections = false;
    initialSelectionSignature = null;
    subscription;

    @wire(MessageContext) messageContext;

    subIndustryPicklistData;
    @wire(getPicklistValues, { recordTypeId: '$recordTypeId', fieldApiName: SUB_INDUSTRY_FIELD })
    wiredSubIndustryPicklist({ data }) {
        if (data) {
            this.subIndustryPicklistData = data;
        }
    }

    connectedCallback() {
        this.subscribeToLeadStageChannel();
    }

    disconnectedCallback() {
        this.unsubscribeFromLeadStageChannel();
    }

    renderedCallback() {
        if (!this.isEditMode || !this.shouldValidateStageFields) {
            return;
        }

        const validationResult = this.validateStageRequiredFields({ focusFirst: true });
        if (!validationResult.hasInputs) {
            return;
        }

        this.shouldValidateStageFields = false;
    }

    @wire(getRecord, { recordId: '$recordId', fields: '$stageValidationFieldList' })
    wiredLeadRecord({ data }) {
        if (!data) {
            return;
        }

        this.recordTypeId = data.recordTypeId;
        this.currentStatus = data.fields?.Status?.value || this.currentStatus;
        this.currentRelatedVendorsValue = data.fields?.Related_Vendors__c?.value || null;
        this.recordFieldValues = Object.keys(data.fields || {}).reduce((accumulator, fieldApiName) => {
            accumulator[fieldApiName] = data.fields[fieldApiName]?.value;
            return accumulator;
        }, {});

        // Seed Place of Supply state so the manual "Not Listed" city input renders correctly
        // on entering edit mode without waiting for a fresh onchange.
        if (!this.isEditMode) {
            this.placeOfSupplyValue = this.recordFieldValues.Place_of_Supply__c || '';
            if (this.placeOfSupplyValue === 'Not Listed') {
                this.notListedCity = this.recordFieldValues.City || '';
            } else {
                this.notListedCity = '';
            }
        }
    }

    @wire(getLayout, {
        objectApiName: '$objectApiName',
        layoutType: 'Full',
        mode: 'View',
        recordTypeId: '$recordTypeId'
    })
    wiredLayout({ data }) {
        if (!data) {
            return;
        }
        this.layoutSections = this.buildLayoutSections(data);
    }

    get hasLayoutSections() {
        return this.renderedSections.length > 0 || this.hasStageFieldRows || this.activeVendorBlockVisibility;
    }

    get sectionsBeforeStageBlock() {
        const insertIndex = this.getStageBlockInsertIndex();
        if (insertIndex < 0) {
            return this.renderedSections;
        }
        return this.renderedSections.slice(0, insertIndex);
    }

    get sectionsAfterStageBlock() {
        const insertIndex = this.getStageBlockInsertIndex();
        if (insertIndex < 0) {
            return [];
        }
        return this.renderedSections.slice(insertIndex);
    }

    get shouldRenderStageBlockBeforeSections() {
        return this.getStageBlockInsertIndex() >= 0;
    }

    get shouldRenderStageBlockAfterSections() {
        return this.getStageBlockInsertIndex() < 0;
    }

    get renderedSections() {
        return this.layoutSections
            .map((section) => {
                const rows = section.rows
                    .map((row) => this.buildBaseRenderedRow(row))
                    .filter((row) => row !== null);

                if (rows.length === 0) {
                    return null;
                }

                return {
                    ...section,
                    rows
                };
            })
            .filter((section) => section !== null);
    }

    get stageFieldRows() {
        const requiredSet = new Set(this.requiredFields.map((field) => field.apiName));
        const stageCells = [];
        const seenFieldApiNames = new Set();
        const fullCol = 'slds-col slds-size_1-of-1 slds-large-size_1-of-1';

        const pushStageCell = (fieldApiName, { isStageRequired, colClass = fullCol } = {}) => {
            if (!fieldApiName || seenFieldApiNames.has(fieldApiName)) {
                return;
            }
            seenFieldApiNames.add(fieldApiName);
            const isCity = fieldApiName === 'City';
            stageCells.push({
                key: `stage-cell-${fieldApiName}`,
                fieldApiName,
                isStageRequired: !!isStageRequired,
                isLayoutRequired: false,
                isPlaceOfSupply: fieldApiName === 'Place_of_Supply__c',
                isRequired: !!isStageRequired,
                isCity,
                isHidden: isCity && this.placeOfSupplyValue === 'Not Listed',
                colClass
            });
        };

        this.requiredFields.forEach((field) => {
            const fieldApiName = field?.apiName;
            if (!fieldApiName || fieldApiName === 'Related_Vendors__c') {
                return;
            }

            // Expand Address compound into individual sub-fields so we can hide
            // the City row when Place of Supply = "Not Listed".
            if (fieldApiName === 'Address' || fieldApiName === 'Street') {
                const isStageRequired = requiredSet.has('Address') || requiredSet.has('Street');
                ['CountryCode', 'Street', 'City', 'PostalCode', 'StateCode'].forEach((sub) => {
                    pushStageCell(sub, {
                        // Mark Street required when the stage marks Address required,
                        // mirroring buildSectionRows' Address-row behavior.
                        isStageRequired: isStageRequired && sub === 'Street'
                    });
                });
                return;
            }

            pushStageCell(fieldApiName, { isStageRequired: requiredSet.has(fieldApiName) });
        });

        return this.buildRowsFromCells(stageCells, 'stage-row');
    }

    get hasStageFieldRows() {
        return this.stageFieldRows.length > 0;
    }

    get hasStageSectionContent() {
        return this.hasStageFieldRows || this.activeVendorBlockVisibility;
    }

    get showStageVendorBlock() {
        return this.getVisibleStageFieldSet().has('Related_Vendors__c');
    }

    get showViewVendorBlock() {
        return this.showStageVendorBlock || this.hasSavedRelatedVendors;
    }

    get hasSavedRelatedVendors() {
        return this.hasFieldValue(this.currentRelatedVendorsValue ?? this.recordFieldValues?.Related_Vendors__c);
    }

    get activeVendorBlockVisibility() {
        return this.isEditMode ? this.showStageVendorBlock : this.showViewVendorBlock;
    }

    get stageFieldsSectionHeading() {
        const statusValue = this.statusHint || this.currentStatus;
        return statusValue ? `${statusValue} Fields` : 'Stage Fields';
    }

    isAddressInformationSection(heading) {
        if (!heading) {
            return false;
        }

        return heading.trim().toLowerCase() === 'address information';
    }

    isSystemInformationSection(heading) {
        if (!heading) {
            return false;
        }

        return heading.trim().toLowerCase() === 'system information';
    }

    get stageValidationFieldList() {
        const fieldSet = new Set(BASE_RECORD_FIELDS);

        this.requiredFields.forEach((field) => {
            if (field.apiName) {
                fieldSet.add(`Lead.${field.apiName}`);
                this.getFieldAliases(field.apiName).forEach((alias) => fieldSet.add(`Lead.${alias}`));
            }
        });

        return Array.from(fieldSet);
    }

    get isReadOnlyMode() {
        return !this.isEditMode;
    }

    getVisibleStageFieldSet() {
        const visibleFields = new Set();

        this.requiredFields.forEach((field) => {
            this.addFieldWithAliases(visibleFields, field?.apiName);
        });

        return visibleFields;
    }

    getStageBlockInsertIndex() {
        return this.renderedSections.findIndex((section) => this.isSystemInformationSection(section?.heading));
    }

    handlePathStatusChange(event) {
        this.applyStageRules(event.detail);
    }

    handlePathStageRulesChange(event) {
        this.applyStageRules(event.detail);
    }

    handlePathStageClick(event) {
        const targetStatus = event?.detail?.targetStatus;
        if (targetStatus) {
            this.statusHint = targetStatus;
        }
    }

    subscribeToLeadStageChannel() {
        if (this.subscription) {
            return;
        }

        this.subscription = subscribe(
            this.messageContext,
            LEAD_STAGE_RULES_CHANNEL,
            (message) => this.handleLeadStageMessage(message),
            { scope: APPLICATION_SCOPE }
        );
    }

    unsubscribeFromLeadStageChannel() {
        if (this.subscription) {
            unsubscribe(this.subscription);
            this.subscription = null;
        }
    }

    handleLeadStageMessage(message) {
        const detail = message?.detail;
        if (!detail || !this.recordId || !this.isSameRecord(detail.recordId, this.recordId)) {
            return;
        }

        const eventType = message?.eventType;
        if (eventType === 'stageclick') {
            this.statusHint = detail.targetStatus || this.statusHint;
            return;
        }

        if (eventType === 'statuschangeerror') {
            this.applyStageRules(detail);
            this.stageValidationActive = true;
            if (this.isEditMode) {
                this.shouldValidateStageFields = true;
            }
            return;
        }

        this.applyStageRules(detail);
    }

    isSameRecord(sourceId, targetId) {
        if (!sourceId || !targetId) {
            return false;
        }

        return sourceId.substring(0, 15) === targetId.substring(0, 15);
    }

    applyStageRules(detail) {
        const normalizedFields = this.normalizeRequiredFields(detail);
        this.requiredFields = normalizedFields;
        this.statusHint = detail?.currentStatus || detail?.targetStatus || '';
    }

    handleEditClick() {
        this.isEditMode = true;
        this.pendingSelections = [];
        this.hasSelectionChanges = false;
        this.hasReceivedInitialSelections = false;
        this.initialSelectionSignature = null;
        if (this.stageValidationActive) {
            this.shouldValidateStageFields = true;
        }
    }

    handleCancelClick() {
        this.isEditMode = false;
        this.stageValidationActive = false;
        this.shouldValidateStageFields = false;
        this.pendingSelections = [];
        this.hasSelectionChanges = false;
        this.hasReceivedInitialSelections = false;
        this.initialSelectionSignature = null;
    }

    async handleSaveClick() {
        const editForm = this.template.querySelector('lightning-record-edit-form');
        if (!editForm) {
            return;
        }

        const fields = this.getFormFieldValues();
        const statusToValidate = fields?.Status || this.currentStatus;

        // Run all validations before any early return so that every error
        // (including the vendor toast) is always shown to the user.
        const visibleFieldValidity = this.validateVisibleFieldInputs();
        const landlineValid = this.validateLandlineField(fields?.Phone, fields);
        const vendorValid = this.validateRelatedVendorsForContacted(statusToValidate, fields);
        const stageResult = this.validateStageRequiredFields({ focusFirst: true });

        if (!visibleFieldValidity || !landlineValid || !vendorValid || !stageResult.isValid) {
            return;
        }

        this.isLoading = true;
        try {
            await this.submitFormWithDerivedValues(fields, editForm);
        } catch (error) {
            this.isLoading = false;
        }
    }

    async handleSubmit(event) {
        event.preventDefault();

        const statusToValidate = event?.detail?.fields?.Status || this.currentStatus;

        // Run all validations before any early return (same pattern as handleSaveClick).
        const visibleFieldValidity = this.validateVisibleFieldInputs();
        const landlineValid = this.validateLandlineField(event?.detail?.fields?.Phone, event?.detail?.fields);
        const vendorValid = this.validateRelatedVendorsForContacted(statusToValidate, event?.detail?.fields);
        const stageResult = this.validateStageRequiredFields({ focusFirst: true });

        if (!visibleFieldValidity || !landlineValid || !vendorValid || !stageResult.isValid) {
            this.isLoading = false;
            return;
        }

        this.isLoading = true;
        try {
            await this.submitFormWithDerivedValues(event.detail.fields, event.target);
        } catch (error) {
            this.isLoading = false;
        }
    }

    async submitFormWithDerivedValues(fields, editForm) {
        const submittedFields = { ...fields };

        // When Place of Supply = "Not Listed", store the manual city entry in the City field.
        const posValue = submittedFields.Place_of_Supply__c || this.placeOfSupplyValue;
        if (posValue === 'Not Listed') {
            const manualCity = (this.notListedCity || '').trim();
            if (!manualCity) {
                this.dispatchEvent(new ShowToastEvent({
                    title: 'Validation Error',
                    message: 'Enter the city name for "Not Listed" Place of Supply.',
                    variant: 'error'
                }));
                this.isLoading = false;
                throw new Error('Missing manual city for Not Listed Place of Supply');
            }
            submittedFields.City = manualCity;
        }


        // lightning-record-edit-form.submit() requires individual sub-fields for compound
        // address fields (Street, City, State, PostalCode, Country), not the compound
        // Address object that lightning-input-field.value returns.
        
        if (submittedFields.Address && typeof submittedFields.Address === 'object') {
            const addr = submittedFields.Address;
            // Compound address value uses PascalCase keys. State/Country picklists enabled
            // on this org, so use StateCode/CountryCode instead of State/Country.
            submittedFields.Street = addr.Street ?? null;
            submittedFields.City = addr.City ?? null;
            submittedFields.StateCode = addr.StateCode ?? null;
            submittedFields.PostalCode = addr.PostalCode ?? null;
            submittedFields.CountryCode = addr.CountryCode ?? null;
            delete submittedFields.Address;
            
        } else if (submittedFields.Address !== undefined) {
            console.warn('[viewLeadRecord] Address value was not expanded - unexpected type:', typeof submittedFields.Address, submittedFields.Address);
        }

        // Expand compound Name field into individual sub-fields.
        // Salesforce returns PascalCase keys (Salutation, FirstName, LastName).
        if (submittedFields.Name && typeof submittedFields.Name === 'object') {
            const n = submittedFields.Name;
            submittedFields.Salutation = n.Salutation ?? n.salutation ?? null;
            submittedFields.FirstName  = n.FirstName  ?? n.firstName  ?? null;
            submittedFields.LastName   = n.LastName   ?? n.lastName   ?? null;
            delete submittedFields.Name;
        }

        const latestSelections = this.getLatestSelections();
        const relatedVendorsValue = this.getRelatedVendorsFieldValue(latestSelections);
        if (relatedVendorsValue !== undefined) {
            submittedFields.Related_Vendors__c = relatedVendorsValue;
        }

        const mergedValues = { ...this.recordFieldValues, ...submittedFields };
        const formattedPhone = await this.formatPhoneUsingCity(mergedValues);

        if (this.hasFieldValue(formattedPhone)) {
            submittedFields.Phone = formattedPhone;
        }

        await editForm.submit(submittedFields);
    }

    async handleEditSuccess(event) {
        const leadId = event?.detail?.id || this.recordId;

        if (this.hasSelectionChanges) {
            const lookupCmp = this.template.querySelector('c-dependent-multi-select-lookup');
            const latestSelections =
                lookupCmp && typeof lookupCmp.getSelections === 'function'
                    ? lookupCmp.getSelections()
                    : this.pendingSelections;

            try {
                await saveSelections({
                    leadId,
                    selectionsJson: JSON.stringify(Array.isArray(latestSelections) ? latestSelections : [])
                });
            } catch (error) {
                this.dispatchEvent(
                    new ShowToastEvent({
                        title: 'Warning',
                        message: 'Lead saved but vendor selections could not be saved.',
                        variant: 'warning'
                    })
                );
            }
        }

        this.isLoading = false;
        this.isEditMode = false;
        this.stageValidationActive = false;
        this.shouldValidateStageFields = false;
        this.pendingSelections = [];
        this.hasSelectionChanges = false;
        this.hasReceivedInitialSelections = false;
        this.initialSelectionSignature = null;

        // After toggling to view mode, refresh vendor chips so latest selections are shown immediately.
        await new Promise((resolve) => {
            setTimeout(resolve, 0);
        });
        const vendorChips = this.template.querySelector('c-lead-vendor-chips');
        if (vendorChips && typeof vendorChips.refresh === 'function') {
            try {
                await vendorChips.refresh();
            } catch (error) {
                // Non-blocking: record save already succeeded.
            }
        }

        this.dispatchEvent(
            new ShowToastEvent({
                title: 'Success',
                message: 'Lead updated successfully.',
                variant: 'success'
            })
        );
    }

    handleEditError(event) {
        this.isLoading = false;
        // Server-side validation/page errors are rendered by <lightning-messages>.
        // Keep this hook for diagnostics.
        // eslint-disable-next-line no-console
        console.error('Lead update failed', event?.detail);
    }

    handleSelectionsChange(event) {
        const payload = event?.detail;
        const normalizedSelections = Array.isArray(payload) ? JSON.parse(JSON.stringify(payload)) : [];
        const selectionSignature = this.buildSelectionSignature(normalizedSelections);

        this.pendingSelections = normalizedSelections;

        if (!this.hasReceivedInitialSelections) {
            this.hasReceivedInitialSelections = true;
            this.initialSelectionSignature = selectionSignature;
            this.hasSelectionChanges = false;
            return;
        }

        this.hasSelectionChanges = selectionSignature !== this.initialSelectionSignature;
    }

    getFormFieldValues() {
        const values = {};
        const inputFields = this.template.querySelectorAll('lightning-input-field');
        (inputFields || []).forEach((field) => {
            if (field?.fieldName && !field.disabled && field.value !== null && field.value !== undefined) {
                values[field.fieldName] = field.value;
            }
        });
        return values;
    }

    validateVisibleFieldInputs() {
        const inputFields = this.template.querySelectorAll('lightning-input-field');
        if (!inputFields || inputFields.length === 0) {
            return true;
        }

        // Stage-required fields are validated separately by validateStageRequiredFields()
        // which respects the stageValidationActive guard. Skipping them here prevents
        // the DOM required attribute from blocking save unconditionally.
        const stageRequiredApiNames = new Set(
            this.requiredFields.map((f) => f.apiName).filter(Boolean)
        );

        return [...inputFields].reduce((isValid, field) => {
            if (typeof field.reportValidity !== 'function') {
                return isValid;
            }
            if (field.disabled) {
                return isValid;
            }
            if (stageRequiredApiNames.has(field.fieldName)) {
                return isValid;
            }
            return field.reportValidity() && isValid;
        }, true);
    }

    validateLandlineField(phoneValue, submittedFields = {}) {
        const landlineField = this.template.querySelector('lightning-input-field[field-name="Phone"]');
        const stdCode = submittedFields?.STD_Code__c || this.recordFieldValues?.STD_Code__c;
        const effectivePhoneValue = phoneValue !== undefined ? phoneValue : this.recordFieldValues?.Phone;


        const isExisting = this.isExistingLandlineValue(effectivePhoneValue, stdCode);
        if (isExisting) {
            this.applyLandlineValidationMessage(landlineField, '');
            return true;
        }

        const localDigits = this.extractLandlineLocalDigits(effectivePhoneValue, stdCode);
        if (!this.hasFieldValue(localDigits)) {
            this.applyLandlineValidationMessage(landlineField, '');
            return true;
        }

        const isValid = /^[0-9]{8}$/.test(localDigits);
        this.applyLandlineValidationMessage(
            landlineField,
            isValid ? '' : 'Landline is restricted to 8 Characters. No Special Characters Allowed'
        );
        return isValid;
    }

    isExistingLandlineValue(phoneValue, stdCodeRaw) {
        const currentPhoneValue = this.recordFieldValues?.Phone;
        if (!this.hasFieldValue(phoneValue) || !this.hasFieldValue(currentPhoneValue)) {
            return false;
        }

        const currentStdCode = this.recordFieldValues?.STD_Code__c || stdCodeRaw;
        const submittedDigits = this.onlyDigits(phoneValue);
        const currentDigits = this.onlyDigits(currentPhoneValue);
        if (this.hasFieldValue(submittedDigits) && submittedDigits === currentDigits) {
            return true;
        }

        const submittedLocalDigits = this.extractLandlineLocalDigits(phoneValue, stdCodeRaw);
        const currentLocalDigits = this.extractLandlineLocalDigits(currentPhoneValue, currentStdCode);

        return this.hasFieldValue(submittedLocalDigits) && submittedLocalDigits === currentLocalDigits;
    }

    extractLandlineLocalDigits(phoneRaw, stdCodeRaw) {
        if (!this.hasFieldValue(phoneRaw)) {
            return null;
        }

        const phoneText = String(phoneRaw).trim();
        const segments = phoneText.split('-').map((segment) => segment.trim()).filter((segment) => segment !== '');
        if (segments.length >= 3) {
            const segmentStdCode = segments[segments.length - 2];
            return this.stripDialingPrefixes(
                this.onlyDigits(segments[segments.length - 1]),
                this.buildStdCodeCandidates(stdCodeRaw, segmentStdCode)
            );
        }

        const digits = this.onlyDigits(phoneRaw);
        if (!this.hasFieldValue(digits)) {
            return null;
        }

        return this.stripDialingPrefixes(digits, this.buildStdCodeCandidates(stdCodeRaw));
    }

    buildStdCodeCandidates(...stdCodeValues) {
        const candidates = new Set();

        stdCodeValues.forEach((value) => {
            const digits = this.onlyDigits(value);
            if (!this.hasFieldValue(digits)) {
                return;
            }

            candidates.add(digits);

            const withoutLeadingZero = digits.replace(/^0+/, '');
            if (this.hasFieldValue(withoutLeadingZero)) {
                candidates.add(withoutLeadingZero);
                candidates.add('0' + withoutLeadingZero);
            }
        });

        return Array.from(candidates).sort((left, right) => right.length - left.length);
    }

    stripDialingPrefixes(phoneDigits, stdCodeCandidates = []) {
        if (!this.hasFieldValue(phoneDigits)) {
            return null;
        }

        const digits = this.onlyDigits(phoneDigits);
        if (!this.hasFieldValue(digits)) {
            return null;
        }

        const valuesToCheck = [digits];
        if (digits.startsWith(INDIA_COUNTRY_CODE) && digits.length > INDIA_COUNTRY_CODE.length) {
            valuesToCheck.push(digits.substring(INDIA_COUNTRY_CODE.length));
        }

        for (let index = 0; index < valuesToCheck.length; index += 1) {
            const candidate = valuesToCheck[index];
            if (candidate.length === 8) {
                return candidate;
            }

            for (let codeIndex = 0; codeIndex < stdCodeCandidates.length; codeIndex += 1) {
                const stdCode = stdCodeCandidates[codeIndex];
                if (!this.hasFieldValue(stdCode) || !candidate.startsWith(stdCode) || candidate.length <= stdCode.length) {
                    continue;
                }

                const strippedCandidate = candidate.substring(stdCode.length);
                if (strippedCandidate.length === 8) {
                    return strippedCandidate;
                }

                valuesToCheck.push(strippedCandidate);
            }
        }

        return digits;
    }

    applyLandlineValidationMessage(landlineField, message) {
        if (landlineField && typeof landlineField.setCustomValidity === 'function') {
            landlineField.setCustomValidity(message || '');
            if (typeof landlineField.reportValidity === 'function') {
                landlineField.reportValidity();
            }
            return;
        }

        if (message) {
            this.dispatchEvent(
                new ShowToastEvent({
                    title: 'Validation Error',
                    message,
                    variant: 'error'
                })
            );
        }
    }

    validateRelatedVendorsForContacted(statusValue, submittedFields) {
        if (statusValue !== 'Contacted') {
            this.setRelatedVendorFieldValidity('');
            return true;
        }

        const latestSelections = this.getLatestSelections();
        const incomingValue = submittedFields?.Related_Vendors__c;
        const effectiveValue =
            incomingValue !== undefined
                ? incomingValue
                : this.getRelatedVendorsFieldValue(latestSelections);

        const hasValue = this.hasFieldValue(effectiveValue);
        const errorText = hasValue ? '' : 'Vendor / Principal is required for Contacted stage.';
        this.setRelatedVendorFieldValidity(errorText);

        if (!hasValue) {
            this.dispatchEvent(
                new ShowToastEvent({
                    title: 'Validation Error',
                    message: errorText,
                    variant: 'error'
                })
            );
        }

        return hasValue;
    }

    validateVendorSelection() {
        if (!this.showStageVendorBlock) {
            return true;
        }

        const latestSelections = this.getLatestSelections();
        const relatedVendorsValue = this.getRelatedVendorsFieldValue(latestSelections);
        const hasValue = this.hasFieldValue(relatedVendorsValue);

        if (!hasValue) {
            this.dispatchEvent(
                new ShowToastEvent({
                    title: 'Validation Error',
                    message: 'Please select at least one Related Vendor / Principal before submitting.',
                    variant: 'error'
                })
            );
            return false;
        }

        return true;
    }

    setRelatedVendorFieldValidity(errorText) {
        const relatedVendorField = this.template.querySelector('lightning-input-field[field-name="Related_Vendors__c"]');
        if (!relatedVendorField || typeof relatedVendorField.setCustomValidity !== 'function') {
            return;
        }

        relatedVendorField.setCustomValidity(errorText || '');
        if (typeof relatedVendorField.reportValidity === 'function') {
            relatedVendorField.reportValidity();
        }
    }

    getLatestSelections() {
        const lookupCmp = this.template.querySelector('c-dependent-multi-select-lookup');
        if (lookupCmp && typeof lookupCmp.getSelections === 'function') {
            return lookupCmp.getSelections();
        }
        return this.pendingSelections;
    }

    buildRelatedVendorsValue(selections) {
        if (!Array.isArray(selections)) {
            return undefined;
        }
        if (selections.length === 0) {
            return null;
        }
        return JSON.stringify(selections);
    }

    getRelatedVendorsFieldValue(selections) {
        const relatedVendorsValue = this.buildRelatedVendorsValue(selections);
        if (relatedVendorsValue !== null) {
            return relatedVendorsValue;
        }

        if (this.hasSelectionChanges) {
            return null;
        }

        return this.currentRelatedVendorsValue ?? this.recordFieldValues?.Related_Vendors__c;
    }

    buildSelectionSignature(selections) {
        if (!Array.isArray(selections) || selections.length === 0) {
            return '[]';
        }

        const normalizedSelections = selections
            .map((selection) => ({
                vendorAccountId: selection?.vendorAccountId || '',
                productNames: Array.isArray(selection?.productNames)
                    ? [...selection.productNames].filter(Boolean).sort()
                    : []
            }))
            .sort((left, right) => left.vendorAccountId.localeCompare(right.vendorAccountId));

        return JSON.stringify(normalizedSelections);
    }

    buildLayoutSections(layoutData) {
        const layoutSections = this.extractSections(layoutData);

        return layoutSections.map((section, sectionIndex) => ({
            key: `section-${sectionIndex}`,
            heading: section?.heading || section?.label || `Section ${sectionIndex + 1}`,
            rows: this.buildSectionRows(section?.layoutRows || section?.rows || [], sectionIndex)
        }));
    }

    extractSections(layoutData) {
        if (Array.isArray(layoutData?.sections)) {
            return layoutData.sections;
        }
        if (Array.isArray(layoutData?.layoutSections)) {
            return layoutData.layoutSections;
        }

        const objectLayouts = layoutData?.layouts?.[this.objectApiName];
        if (!objectLayouts) {
            return [];
        }

        const selectedRecordTypeId =
            (this.recordTypeId && objectLayouts[this.recordTypeId] && this.recordTypeId) || Object.keys(objectLayouts)[0];
        const recordTypeLayouts = objectLayouts[selectedRecordTypeId] || objectLayouts[Object.keys(objectLayouts)[0]];
        const byType = recordTypeLayouts?.Full || recordTypeLayouts;
        const byMode = byType?.View || byType?.Edit || byType?.Create || byType;

        return byMode?.sections || byMode?.layoutSections || [];
    }

    buildSectionRows(layoutRows, sectionIndex) {
        const half = 'slds-col slds-size_1-of-1 slds-large-size_1-of-2';
        const full = 'slds-col slds-size_1-of-1';
        const expandedRows = [];

        layoutRows.forEach((row, rowIndex) => {
            const rowItems = row?.layoutItems || row?.items || [];
            const hasAddressField = rowItems.some(
                (item) => this.extractFieldApiName(item) === 'Address'
            );

            if (hasAddressField) {
                const addressItem = rowItems.find((item) => this.extractFieldApiName(item) === 'Address');
                const addressRequired = !!addressItem?.required;
                [
                    [['CountryCode', half], [null, half]],
                    [['Street', full],      [null, half]],
                    [['City', half],        [null, half]],
                    [['PostalCode', half],  ['StateCode', half]]
                ].forEach(([left, right], subIndex) => {
                    expandedRows.push({
                        key: `row-${sectionIndex}-${rowIndex}-addr-${subIndex}`,
                        cells: [left, right].map(([fieldApiName, colClass], cellIndex) => ({
                            key: `cell-${sectionIndex}-${rowIndex}-addr-${subIndex}-${cellIndex}`,
                            fieldApiName: fieldApiName || null,
                            colClass,
                            isLayoutRequired: !!fieldApiName && addressRequired && fieldApiName === 'Street',
                            isPlaceOfSupply: false
                        }))
                    });
                });
            } else {
                const cells = rowItems.map((item, cellIndex) => {
                    const fieldApiName = this.extractFieldApiName(item);
                    return {
                        key: `cell-${sectionIndex}-${rowIndex}-${cellIndex}`,
                        fieldApiName,
                        colClass: half,
                        isLayoutRequired: !!item?.required,
                        isPlaceOfSupply: fieldApiName === 'Place_of_Supply__c'
                    };
                });

                while (cells.length < 2) {
                    cells.push({
                        key: `cell-${sectionIndex}-${rowIndex}-pad-${cells.length}`,
                        fieldApiName: null,
                        colClass: half,
                        isLayoutRequired: false,
                        isPlaceOfSupply: false
                    });
                }

                expandedRows.push({
                    key: `row-${sectionIndex}-${rowIndex}`,
                    cells: cells.slice(0, 2)
                });
            }
        });

        return expandedRows;
    }

    buildBaseRenderedRow(row) {
        const visibleCells = row.cells
            .map((cell) => {
                if (!cell.fieldApiName) {
                    return null;
                }

                if (STAGE_DEPENDENT_FIELDS.has(cell.fieldApiName)) {
                    return null;
                }

                const isCity = cell.fieldApiName === 'City';
                return {
                    ...cell,
                    isStageRequired: false,
                    isRequired: !!cell.isLayoutRequired,
                    isCity,
                    isHidden: isCity && this.placeOfSupplyValue === 'Not Listed'
                };
            })
            .filter((cell) => cell !== null);

        if (visibleCells.length === 0) {
            return null;
        }

        return {
            ...row,
            cells: this.padCells(visibleCells, row.key)
        };
    }

    // Sub-fields that belong to the compound Name field
    NAME_SUBFIELDS = new Set(['Salutation', 'FirstName', 'LastName', 'Suffix']);

    extractFieldApiName(layoutItem) {
        const components = layoutItem?.layoutComponents || layoutItem?.components || [];
        const apiNames = components
            .map((c) => this.normalizeFieldApiName(c?.apiName || c?.fieldApiName))
            .filter(Boolean);

        // Collapse Name compound sub-fields into a single 'Name' field
        if (apiNames.some((n) => this.NAME_SUBFIELDS.has(n))) {
            return 'Name';
        }

        return apiNames[0] || null;
    }

    normalizeFieldApiName(apiName) {
        if (!apiName || typeof apiName !== 'string') {
            return null;
        }

        return apiName.includes('.') ? apiName.split('.').pop() : apiName;
    }

    normalizeRequiredFields(detail) {
        const source = detail || {};
        const apiNames = Array.isArray(source.requiredFieldApiNames) ? source.requiredFieldApiNames : [];
        const labels = Array.isArray(source.requiredFieldLabels) ? source.requiredFieldLabels : [];

        if (Array.isArray(source.requiredFields) && source.requiredFields.length > 0) {
            return source.requiredFields
                .map((field, index) => {
                    if (typeof field === 'string') {
                        return {
                            apiName: field,
                            label: labels[index] || field
                        };
                    }

                    const apiName = field?.apiName || apiNames[index];
                    if (!apiName) {
                        return null;
                    }

                    return {
                        apiName,
                        label: field?.label || labels[index] || apiName
                    };
                })
                .filter((field) => field !== null);
        }

        return apiNames.map((apiName, index) => ({
            apiName,
            label: labels[index] || apiName
        }));
    }

    validateStageRequiredFields({ focusFirst }) {
        const requiredApiNames = new Set();
        this.requiredFields.forEach((field) => {
            if (!field?.apiName) {
                return;
            }
            requiredApiNames.add(field.apiName);
            this.getFieldAliases(field.apiName).forEach((alias) => requiredApiNames.add(alias));
        });

        const inputFields = this.template.querySelectorAll('lightning-input-field');
        if (!inputFields || inputFields.length === 0) {
            return { isValid: true, hasInputs: false };
        }

        let isValid = true;
        let focused = false;

        inputFields.forEach((field) => {
            const apiName = field.fieldName;
            const shouldValidate = this.stageValidationActive && requiredApiNames.has(apiName);

            if (!shouldValidate) {
                if (typeof field.setCustomValidity === 'function') {
                    field.setCustomValidity('');
                }
                if (typeof field.reportValidity === 'function') {
                    field.reportValidity();
                }
                return;
            }

            // Skip required validation for disabled fields (e.g. dependent picklists
            // like Sub_Industry__c when no sub-industries exist for the selected industry).
            if (field.disabled) {
                if (typeof field.setCustomValidity === 'function') {
                    field.setCustomValidity('');
                }
                if (typeof field.reportValidity === 'function') {
                    field.reportValidity();
                }
                return;
            }

            // Skip fields whose value is undefined — the lightning-input-field has not
            // finished initializing yet (common on the first edit after page load).
            if (field.value === undefined) {
                if (typeof field.setCustomValidity === 'function') {
                    field.setCustomValidity('');
                }
                if (typeof field.reportValidity === 'function') {
                    field.reportValidity();
                }
                return;
            }

            // Dependent picklists with no options for the current controlling-field value
            // render with only --None-- and value="" but are not marked disabled by Salesforce.
            // Use picklist metadata to check if any options exist for the current controlling value.
            if (field.value === '' && !this.dependentPicklistHasOptions(apiName)) {
                if (typeof field.setCustomValidity === 'function') {
                    field.setCustomValidity('');
                }
                if (typeof field.reportValidity === 'function') {
                    field.reportValidity();
                }
                return;
            }

            const hasValue = this.hasAddressOrFieldValue(field.value);
            if (typeof field.setCustomValidity === 'function') {
                field.setCustomValidity(hasValue ? '' : 'This field is required.');
            }
            if (typeof field.reportValidity === 'function') {
                field.reportValidity();
            }

            if (!hasValue) {
                isValid = false;
                if (focusFirst && !focused && typeof field.focus === 'function') {
                    field.focus();
                    focused = true;
                }
            }
        });

        return { isValid, hasInputs: true };
    }

    getFieldAliases(apiName) {
        return FIELD_ALIASES[apiName] || [];
    }

    addFieldWithAliases(fieldSet, apiName) {
        if (!apiName) {
            return;
        }

        fieldSet.add(apiName);
        this.getFieldAliases(apiName).forEach((alias) => fieldSet.add(alias));
    }

    buildRowsFromCells(cells, rowPrefix) {
        const rows = [];
        for (let index = 0; index < cells.length; index += 2) {
            rows.push({
                key: `${rowPrefix}-${index / 2}`,
                cells: this.padCells(cells.slice(index, index + 2), `${rowPrefix}-${index / 2}`)
            });
        }
        return rows;
    }

    padCells(cells, rowKey) {
        const paddedCells = [...cells];
        while (paddedCells.length < 2) {
            paddedCells.push({
                key: `${rowKey}-pad-${paddedCells.length}`,
                fieldApiName: null,
                isStageRequired: false,
                isLayoutRequired: false,
                isPlaceOfSupply: false,
                isRequired: false,
                colClass: 'slds-col slds-size_1-of-1 slds-large-size_1-of-2'
            });
        }
        return paddedCells.slice(0, 2);
    }

    async formatPhoneUsingCity(values) {
        const currentPhone = values.Phone;
        if (!this.hasFieldValue(currentPhone)) {
            return currentPhone;
        }

        const stdCode = await this.resolveStdCode(values);
        if (!this.hasFieldValue(stdCode)) {
            return currentPhone;
        }

        return this.buildPhoneWithStd(currentPhone, stdCode);
    }

    async resolveStdCode(values) {
        const cityOrPlaceValue = values.City;

        if (this.hasFieldValue(cityOrPlaceValue)) {
            try {
                const mappedStdCode = await getStdCodeByCityName({ cityName: cityOrPlaceValue });
                if (this.hasFieldValue(mappedStdCode)) {
                    return mappedStdCode;
                }
            } catch (error) {
                // Fall through.
            }
        }

        return values.STD_Code__c;
    }

    buildPhoneWithStd(phoneRaw, stdCodeRaw) {
        const stdCode = this.onlyDigits(stdCodeRaw);
        const localPhone = this.extractLandlineLocalDigits(phoneRaw, stdCode);

        if (!this.hasFieldValue(stdCode) || stdCode === INDIA_COUNTRY_CODE || !this.hasFieldValue(localPhone)) {
            return phoneRaw;
        }

        return '+' + INDIA_COUNTRY_CODE + '-' + stdCode + '-' + localPhone;
    }

    extractLocalPhoneNumber(phoneRaw, stdCodeRaw) {
        return this.extractLandlineLocalDigits(phoneRaw, stdCodeRaw);
    }

    onlyDigits(rawValue) {
        if (!this.hasFieldValue(rawValue)) {
            return null;
        }
        return String(rawValue).replace(/[^0-9]/g, '');
    }

    dependentPicklistHasOptions(fieldApiName) {
        if (fieldApiName !== 'Sub_Industry__c') {
            return true;
        }
        // Sub_Industry__c is shown for context but is not server-required (validation rule
        // Contacted_Status_Mandatory_Fields does not check it), so always skip required validation.
        return false;
    }

    hasFieldValue(value) {
        if (value === null || value === undefined) {
            return false;
        }
        if (typeof value === 'string') {
            return value.trim() !== '';
        }
        if (Array.isArray(value)) {
            return value.length > 0;
        }
        return true;
    }

    // For compound address fields, lightning-input-field.value returns an object even when
    // all sub-fields are empty. This checks that at least one address sub-field has a value.
    hasAddressOrFieldValue(value) {
        if (value === null || value === undefined) {
            return false;
        }
        if (typeof value === 'object' && !Array.isArray(value)) {
            return Object.values(value).some(
                (subVal) => subVal !== null && subVal !== undefined && String(subVal).trim() !== ''
            );
        }
        return this.hasFieldValue(value);
    }
}

function buildStageDependentFieldSet() {
    const fieldSet = new Set();

    (PATH_DEFINITIONS || []).forEach((stepDefinition) => {
        (stepDefinition.requiredFields || []).forEach((fieldConfig) => {
            const apiName = fieldConfig?.apiName;
            if (!apiName) {
                return;
            }

            fieldSet.add(apiName);
            (FIELD_ALIASES[apiName] || []).forEach((alias) => fieldSet.add(alias));
        });
    });

    return fieldSet;
}