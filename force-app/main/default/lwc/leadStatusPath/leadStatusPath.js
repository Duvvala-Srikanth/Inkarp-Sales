import { LightningElement, api, wire } from 'lwc';
import { ShowToastEvent } from 'lightning/platformShowToastEvent';
import { getObjectInfo, getPicklistValuesByRecordType } from 'lightning/uiObjectInfoApi';
import { getRecord } from 'lightning/uiRecordApi';
import { refreshApex } from '@salesforce/apex';
import { publish, MessageContext } from 'lightning/messageService';
import LEAD_OBJECT from '@salesforce/schema/Lead';
import LEAD_STAGE_RULES_CHANNEL from '@salesforce/messageChannel/LeadStageRules__c';
import updateLeadStatus from '@salesforce/apex/LeadStatusPathController.updateLeadStatus';
import { buildStatusChangeDetail } from 'c/leadStatusPathEventMapper';
import {
    PATH_DEFINITIONS,
    buildLeadRecordFields,
    getRequiredFieldLabels,
    getRequiredFieldsForStatus,
    getPathDefinitionMap
} from 'c/leadStatusPathFieldMapper';

const STAGE_PREPARATION_STATUSES = new Set(['On Hold', 'Disqualified', 'Closed - Not Converted']);

export default class LeadStatusPath extends LightningElement {
    @api recordId;
    @api objectApiName = 'Lead';

    defaultRecordTypeId;
    recordTypeId;
    currentStatus = '';
    selectedStatus = '';
    isConverted = false;
    isLoading = false;
    errorMessage = '';
    availableStatuses = [];
    pathDefinitions = PATH_DEFINITIONS;
    isStagePreparationModalOpen = false;
    modalStatus = '';
    wiredLeadRecordResult;
    @wire(MessageContext) messageContext;

    // Core fields are required — getRecord errors if these are inaccessible.
    // All other stage fields are optional — FLS issues on them won't break the wire.
    get coreRecordFields() {
        return ['Lead.Status', 'Lead.IsConverted'];
    }

    get optionalRecordFields() {
        const core = new Set(this.coreRecordFields);
        return buildLeadRecordFields(this.pathDefinitions).filter((f) => !core.has(f));
    }

    @wire(getObjectInfo, { objectApiName: LEAD_OBJECT })
    wiredObjectInfo({ data }) {
        if (data) {
            this.defaultRecordTypeId = data.defaultRecordTypeId;
        }
    }

    @wire(getRecord, { recordId: '$recordId', fields: '$coreRecordFields', optionalFields: '$optionalRecordFields' })
    wiredLeadRecord(result) {
        this.wiredLeadRecordResult = result;
        const { data, error } = result;

        if (data) {
            this.errorMessage = '';
            this.recordTypeId = data.recordTypeId || this.defaultRecordTypeId;
            this.currentStatus = this.getFieldValue(data, 'Status') || '';
            this.isConverted = this.getFieldValue(data, 'IsConverted') === true;
            if (!this.selectedStatus || this.selectedStatus === this.currentStatus) {
                this.selectedStatus = this.currentStatus;
            }
            this.notifyStageRules(this.selectedStatus || this.currentStatus, 'recordload');
        } else if (error) {
            this.errorMessage = 'Unable to load the lead path.';
        }
    }

    @wire(getPicklistValuesByRecordType, {
        objectApiName: LEAD_OBJECT,
        recordTypeId: '$effectiveRecordTypeId'
    })
    wiredPicklistValuesByRecordType({ data }) {
        if (data?.picklistFieldValues?.Status?.values) {
            this.availableStatuses = data.picklistFieldValues.Status.values.map((item) => ({
                label: item.label,
                value: item.value
            }));
        }
    }

    get effectiveRecordTypeId() {
        return this.recordTypeId || this.defaultRecordTypeId;
    }

    get hasSteps() {
        return this.orderedStatuses.length > 0;
    }

    get orderedStatuses() {
        if (this.availableStatuses.length > 0) {
            return this.availableStatuses.map((item) => item.value);
        }
        return this.pathDefinitions.map((item) => item.status);
    }

    get pathDefinitionMap() {
        return getPathDefinitionMap(this.pathDefinitions);
    }

    get steps() {
        const orderedStatuses = this.orderedStatuses;
        const statusLabels = new Map(this.availableStatuses.map((item) => [item.value, item.label]));
        const currentIndex = orderedStatuses.indexOf(this.currentStatus);
        const selectedValue = this.selectedStatus || this.currentStatus;

        return orderedStatuses
            .map((statusValue) => {
                const stepIndex = orderedStatuses.indexOf(statusValue);
                const isCurrent = statusValue === this.currentStatus;
                const isSelected = statusValue === selectedValue;
                const isCompleted = currentIndex >= 0 && stepIndex < currentIndex;
                const isLocked = this.isStepLocked(statusValue);

                return {
                    value: statusValue,
                    label: statusLabels.get(statusValue) || statusValue,
                    isCurrent,
                    isSelected,
                    isDisabled: this.isStepDisabled(statusValue, isCurrent),
                    buttonClass: this.buildStepClass({ isCurrent, isSelected, isCompleted, isLocked })
                };
            });
    }

    get selectedStepLabel() {
        const step = this.steps.find((item) => item.value === this.selectedStatus);
        return step?.label || this.selectedStatus || this.currentStatus || 'Lead Path';
    }

    get selectedStepHelpText() {
        return this.getStepDefinition(this.selectedStatus)?.helpText || 'Select a stage to view its guidance.';
    }

    get selectedStepRequiredFieldsText() {
        return this.getRequiredFieldLabels(this.selectedStatus).join(', ');
    }

    get hasSelectedRequiredFields() {
        return this.getRequiredFields(this.selectedStatus).length > 0;
    }

    get selectedMissingFieldsText() {
        return this.getMissingFields(this.selectedStatus).join(', ');
    }

    get hasSelectedMissingFields() {
        return false;
    }

    get showUnsupportedCurrentStatus() {
        return Boolean(this.currentStatus) && !this.orderedStatuses.includes(this.currentStatus);
    }

    get stagePreparationModalTitle() {
        return this.modalStatus
            ? `Prepare Account and Contact for ${this.modalStatus}`
            : 'Prepare Account and Contact';
    }

    get canCompleteSelectedStatus() {
        if (!this.selectedStatus) {
            return false;
        }

        if (this.selectedStatus === 'Converted') {
            return false;
        }

        if (this.selectedStatus !== this.currentStatus) {
            return true;
        }

        return this.shouldOpenStagePreparationModal(this.selectedStatus);
    }

    get isMarkCompleteDisabled() {
        return this.isLoading
            || this.isConverted
            || !this.canCompleteSelectedStatus;
    }

    async handleStepClick(event) {
        const targetStatus = event.currentTarget?.dataset?.status;
        if (!targetStatus) {
            return;
        }

        this.selectedStatus = targetStatus;
        this.notifyStageRules(targetStatus, 'stepclick');
        this.notifyStageClick(targetStatus, false, '');
    }

    async handleMarkAsComplete() {
        if (this.isMarkCompleteDisabled) {
            return;
        }

        await this.saveStatus(this.selectedStatus);
    }

    async saveStatus(targetStatus) {
        this.isLoading = true;
        this.errorMessage = '';

        try {
            const result = await updateLeadStatus({
                leadId: this.recordId,
                targetStatus
            });

            this.selectedStatus = result.currentStatus;
            await refreshApex(this.wiredLeadRecordResult);

            this.dispatchEvent(
                new ShowToastEvent({
                    title: 'Lead Updated',
                    message: `Lead moved to ${result.currentStatus}.`,
                    variant: 'success'
                })
            );

            this.dispatchEvent(
                new CustomEvent('statuschange', {
                    detail: buildStatusChangeDetail({
                        recordId: result.leadId,
                        previousStatus: result.previousStatus,
                        currentStatus: result.currentStatus,
                        requiredFields: this.getRequiredFields(result.currentStatus)
                    }),
                    bubbles: true,
                    composed: true
                })
            );
            this.publishLeadStageMessage(
                'statuschange',
                buildStatusChangeDetail({
                    recordId: result.leadId,
                    previousStatus: result.previousStatus,
                    currentStatus: result.currentStatus,
                    requiredFields: this.getRequiredFields(result.currentStatus)
                })
            );
            this.notifyStageRules(result.currentStatus, 'statuschange');

            if (this.shouldOpenStagePreparationModal(result.currentStatus)) {
                this.openStagePreparationModal(result.currentStatus);
            }
        } catch (error) {
            this.errorMessage = this.getErrorMessage(error);
            const failureDetail = {
                recordId: this.recordId,
                currentStatus: this.currentStatus,
                targetStatus,
                errorMessage: this.errorMessage,
                requiredFields: this.getRequiredFields(targetStatus),
                requiredFieldApiNames: this.getRequiredFields(targetStatus).map((fieldConfig) => fieldConfig.apiName),
                requiredFieldLabels: this.getRequiredFields(targetStatus).map((fieldConfig) => fieldConfig.label)
            };

            this.dispatchEvent(
                new ShowToastEvent({
                    title: 'Update Failed',
                    message: this.errorMessage,
                    variant: 'error',
                    mode: 'sticky'
                })
            );
            this.dispatchEvent(
                new CustomEvent('statuschangeerror', {
                    detail: failureDetail,
                    bubbles: true,
                    composed: true
                })
            );
            this.publishLeadStageMessage('statuschangeerror', failureDetail);
        } finally {
            this.isLoading = false;
        }
    }

    shouldOpenStagePreparationModal(statusValue) {
        return STAGE_PREPARATION_STATUSES.has(statusValue);
    }

    isStepDisabled(statusValue, isCurrent) {
        if (this.isLoading || this.isConverted || statusValue === 'Converted') {
            return true;
        }

        if (isCurrent && !this.shouldOpenStagePreparationModal(statusValue)) {
            return true;
        }

        return false;
    }

    openStagePreparationModal(statusValue) {
        this.modalStatus = statusValue;
        this.isStagePreparationModalOpen = true;
    }

    handleCloseStagePreparationModal() {
        this.isStagePreparationModalOpen = false;
        this.modalStatus = '';
    }

    notifyStageClick(targetStatus, blocked, reason) {
        const detail = {
            recordId: this.recordId,
            currentStatus: this.currentStatus,
            targetStatus,
            blocked,
            reason: reason || ''
        };

        this.dispatchEvent(
            new CustomEvent('stageclick', {
                detail,
                bubbles: true,
                composed: true
            })
        );

        this.publishLeadStageMessage('stageclick', detail);
    }

    notifyStageRules(targetStatus, source) {
        const requiredFields = this.getRequiredFields(targetStatus);
        const detail = {
            recordId: this.recordId,
            currentStatus: this.currentStatus,
            targetStatus,
            source: source || '',
            requiredFields,
            requiredFieldApiNames: requiredFields.map((fieldConfig) => fieldConfig.apiName),
            requiredFieldLabels: requiredFields.map((fieldConfig) => fieldConfig.label)
        };

        this.dispatchEvent(
            new CustomEvent('stageruleschange', {
                detail,
                bubbles: true,
                composed: true
            })
        );

        this.publishLeadStageMessage('stageruleschange', detail);
    }

    publishLeadStageMessage(eventType, detail) {
        publish(this.messageContext, LEAD_STAGE_RULES_CHANNEL, {
            eventType,
            detail
        });
    }

    getMissingFields(statusValue) {
        const requiredFields = this.getRequiredFields(statusValue);
        return requiredFields
            .filter((fieldConfig) => {
                const fieldValue = this.getFieldValue(this.wiredLeadRecordResult?.data, fieldConfig.apiName);
                return fieldValue === null || fieldValue === undefined || String(fieldValue).trim() === '';
            })
            .map((fieldConfig) => fieldConfig.label);
    }

    getRequiredFields(statusValue) {
        return getRequiredFieldsForStatus(this.pathDefinitions, statusValue);
    }

    getRequiredFieldLabels(statusValue) {
        return getRequiredFieldLabels(this.pathDefinitions, statusValue);
    }

    getStepDefinition(statusValue) {
        return this.pathDefinitionMap.get(statusValue);
    }

    isStepLocked(statusValue) {
        return false;
    }

    buildStepClass({ isCurrent, isSelected, isCompleted, isLocked }) {
        const classes = ['path-step'];
        if (isCurrent) {
            classes.push('path-step_current');
        } else if (isCompleted) {
            classes.push('path-step_complete');
        } else {
            classes.push('path-step_upcoming');
        }
        if (isSelected) {
            classes.push('path-step_selected');
        }
        if (isLocked) {
            classes.push('path-step_locked');
        }
        return classes.join(' ');
    }

    getFieldValue(recordData, apiName) {
        return recordData?.fields?.[apiName]?.value;
    }

    getErrorMessage(error) {
        if (!error) {
            return 'Unknown error';
        }
        if (error.body?.message) {
            return error.body.message;
        }
        if (Array.isArray(error.body?.pageErrors) && error.body.pageErrors.length) {
            return error.body.pageErrors.map((item) => item.message).join('; ');
        }
        if (error.message) {
            return error.message;
        }
        return 'Unknown error';
    }
}