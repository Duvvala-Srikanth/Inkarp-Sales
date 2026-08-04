import { LightningElement, api, wire } from 'lwc';
import { getRecord, updateRecord } from 'lightning/uiRecordApi';
import { ShowToastEvent } from 'lightning/platformShowToastEvent';
import PO_FILE_FIELD from '@salesforce/schema/Quote.PO_File__c';
import ID_FIELD from '@salesforce/schema/Quote.Id';

export default class QuotePOFileUpload extends LightningElement {
    @api recordId;
    poFileUploaded = false;

    @wire(getRecord, { recordId: '$recordId', fields: [PO_FILE_FIELD] })
    wiredRecord({ data }) {
        if (data) {
            this.poFileUploaded = data.fields.PO_File__c.value;
        }
    }

    handleUploadFinished() {
        updateRecord({
            fields: {
                [ID_FIELD.fieldApiName]: this.recordId,
                [PO_FILE_FIELD.fieldApiName]: true
            }
        })
        .then(() => {
            this.poFileUploaded = true;
            this.dispatchEvent(new ShowToastEvent({
                title: 'Success',
                message: 'PO File uploaded successfully.',
                variant: 'success'
            }));
        })
        .catch(error => {
            this.dispatchEvent(new ShowToastEvent({
                title: 'Error updating PO File status',
                message: error.body?.message,
                variant: 'error'
            }));
        });
    }
}