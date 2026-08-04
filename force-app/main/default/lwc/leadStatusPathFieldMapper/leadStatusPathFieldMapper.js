import labelNew from '@salesforce/label/c.LeadPath_HelpText_New';
import labelContactAttempted from '@salesforce/label/c.LeadPath_HelpText_ContactAttempted';
import labelContacted from '@salesforce/label/c.LeadPath_HelpText_Contacted';
import labelProposalShared from '@salesforce/label/c.LeadPath_HelpText_ProposalShared';
import labelOnHold from '@salesforce/label/c.LeadPath_HelpText_OnHold';
import labelDisqualified from '@salesforce/label/c.LeadPath_HelpText_Disqualified';
import labelClosedNotConverted from '@salesforce/label/c.LeadPath_HelpText_ClosedNotConverted';
import labelConverted from '@salesforce/label/c.LeadPath_HelpText_Converted';

const toHelpText = (label) => {
    const text = label ? label.trim() : '';
    return text === 'N/A' ? '' : text;
};

const BASE_LEAD_FIELDS = ['Lead.Status', 'Lead.IsConverted'];

export const PATH_DEFINITIONS = [
    {
        status: 'New',
        helpText: toHelpText(labelNew),
        sequenceIndex: null,
        requiredFields: []
    },
    {
        status: 'Contact Attempted',
        helpText: toHelpText(labelContactAttempted),
        sequenceIndex: null,
        requiredFields: []
    },
    {
        status: 'Contacted',
        helpText: toHelpText(labelContacted),
        sequenceIndex: null,
        requiredFields: [
            { apiName: 'Industry', label: 'Industry' },
            { apiName: 'Sub_Industry__c', label: 'Sub Industry' },
            { apiName: 'Customer_Type__c', label: 'Type of Customer' },
            { apiName: 'Address', label: 'Address' },
            { apiName: 'Related_Vendors__c', label: 'Vendor / Principal' }
        ]
    },
    {
        status: 'Proposal Shared',
        helpText: toHelpText(labelProposalShared),
        sequenceIndex: null,
        requiredFields: []
    },
    {
        status: 'On Hold',
        helpText: toHelpText(labelOnHold),
        sequenceIndex: null,
        requiredFields: [
            { apiName: 'Hold_Reason__c', label: 'Hold Reason' },
            { apiName: 'Follow_Up_Date__c', label: 'Follow Up Date' }
        ]
    },
    {
        status: 'Disqualified',
        helpText: toHelpText(labelDisqualified),
        sequenceIndex: null,
        requiredFields: [{ apiName: 'Disqualified_Reason__c', label: 'Disqualified Reason' }]
    },
    {
        status: 'Closed - Not Converted',
        helpText: toHelpText(labelClosedNotConverted),
        sequenceIndex: null,
        requiredFields: [{ apiName: 'Lost_Reason__c', label: 'Lost Reason' }]
    },
    {
        status: 'Converted',
        helpText: toHelpText(labelConverted),
        sequenceIndex: null,
        requiredFields: []
    }
];

export function buildLeadRecordFields(pathDefinitions) {
    const fieldSet = new Set(BASE_LEAD_FIELDS);

    (pathDefinitions || []).forEach((stepDefinition) => {
        (stepDefinition.requiredFields || []).forEach((fieldConfig) => {
            if (fieldConfig?.apiName) {
                fieldSet.add(`Lead.${fieldConfig.apiName}`);
            }
        });
    });

    return Array.from(fieldSet);
}

export function getRequiredFieldsForStatus(pathDefinitions, statusValue) {
    const stepDefinition = (pathDefinitions || []).find((item) => item.status === statusValue);
    return stepDefinition?.requiredFields || [];
}

export function getPathDefinitionMap(pathDefinitions) {
    return new Map((pathDefinitions || []).map((item) => [item.status, item]));
}

export function getRequiredFieldApiNames(pathDefinitions, statusValue) {
    return getRequiredFieldsForStatus(pathDefinitions, statusValue).map((fieldConfig) => fieldConfig.apiName);
}

export function getRequiredFieldLabels(pathDefinitions, statusValue) {
    return getRequiredFieldsForStatus(pathDefinitions, statusValue).map((fieldConfig) => fieldConfig.label);
}