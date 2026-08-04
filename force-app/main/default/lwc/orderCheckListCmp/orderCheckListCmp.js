import { LightningElement, track, wire, api } from 'lwc';
import { ShowToastEvent } from 'lightning/platformShowToastEvent';
import getData from '@salesforce/apex/orderCheckListCtr.getData';
import saveData from '@salesforce/apex/orderCheckListCtr.savedata';
import deleteRecord from '@salesforce/apex/orderCheckListCtr.deleteRecord';
import { RefreshEvent } from 'lightning/refresh';
import { refreshApex } from '@salesforce/apex';
export default class OrderCheckListCmp extends LightningElement {
    todayDate;
    porefrence;
    @api recordId;
    @track wiredResponse = [];
    @track activeSections = ['A', 'B', 'C', 'D', 'E', 'F', 'G', 'H', 'I'];
    @track dataWrapper = {
        orderToOption: [
            { label: 'IIS', value: 'IIS' },
            { label: 'IIPL', value: 'IIPL' },
            { label: 'SSPL', value: 'SSPL' },
            { label: 'AIS', value: 'AIS' }
        ],
        branchOption: [
            { label: 'Hyderabad', value: 'Hyderabad' },
            { label: 'Bengaluru', value: 'Bengaluru' },
            { label: 'Visakhapatnam', value: 'Visakhapatnam' },
            { label: 'Delhi-1', value: 'Delhi-1' },
            { label: 'Delhi-2', value: 'Delhi-2' },
            { label: 'Chandigarh', value: 'Chandigarh' },
            { label: 'Mumbai', value: 'Mumbai' },
            { label: 'Chennai', value: 'Chennai' },
            { label: 'Thiruvananthapuram', value: 'Thiruvananthapuram' },
            { label: 'Pune', value: 'Pune' },
            { label: 'Kolkata', value: 'Kolkata' },
            { label: 'Ahmedabad', value: 'Ahmedabad' },
            { label: 'Vadodara', value: 'Vadodara' }
        ],
        regionOption: [
            { label: 'North', value: 'North' },
            { label: 'South', value: 'South' },
            { label: 'East', value: 'East' },
            { label: 'West', value: 'West' }
        ],
        orderTypeOptions: [
            { label: 'CBW-INR', value: 'CBW-INR' },
            { label: 'FC', value: 'FC' },
            { label: 'INR', value: 'INR' },
            { label: 'SEZ', value: 'SEZ' }
        ],
        customerTypeOptions: [
            { label: 'Government', value: 'Government' },
            { label: 'Private', value: 'Private' },
            { label: 'Dealer', value: 'Dealer' }
        ],
        emdOptions: [
            { label: 'Yes', value: 'Yes' },
            { label: 'No', value: 'No' }
        ],
        bgOptions: [
            { label: 'Yes', value: 'Yes' },
            { label: 'No', value: 'No' }
        ],
        epcgLicenseOptions: [
            { label: 'YES', value: 'YES' },
            { label: 'NO', value: 'NO' }
        ],
        poTermsOptions: [
            { label: 'INR', value: 'INR' }
        ],
        poTermsOptionsForFC: [
            { label: 'CIF', value: 'CIF' },
            { label: 'CIP', value: 'CIP' },
            { label: 'Ex. Works', value: 'Ex. Works' },
            { label: 'FOB', value: 'FOB' },
        ],
        portOptions: [
            { label: 'Ahmedabad', value: 'Ahmedabad' },
            { label: 'Bengaluru', value: 'Bengaluru' },
            { label: 'Chennai', value: 'Chennai' },
            { label: 'Delhi', value: 'Delhi' },
            { label: 'Ernakulam', value: 'Ernakulam' },
            { label: 'Hyderabad', value: 'Hyderabad' },
            { label: 'Kolkata', value: 'Kolkata' },
            { label: 'Mumbai', value: 'Mumbai' },
            { label: 'Pune', value: 'Pune' },
            { label: 'Thiruvananthapuram', value: 'Thiruvananthapuram' }
        ],
        insuranceTermsOptions: [
            { label: 'Warehouse to Warehouse', value: 'Warehouse to Warehouse' },
            { label: 'Warehouse to Port', value: 'Warehouse to Port' }
        ],
        shipmentOptions: [
            { label: 'Air', value: 'Air' },
            { label: 'Ocean', value: 'Ocean' }
        ],
        paymentTermsOption: [
            { label: 'CAD', value: 'CAD' },
            { label: 'Others', value: 'Others' }
        ],
        iqOqScopeOptions: [
            { label: 'Included Free of Cost', value: 'Included Free of Cost' },
            { label: 'Chargeable Extra', value: 'Chargeable Extra' }
        ],
        warrantyDurationOptions: [
            { label: '1', value: '1' },
            { label: '2', value: '2' },
            { label: '3', value: '3' },
            { label: '4', value: '4' },
            { label: '5', value: '5' },
            { label: '6', value: '6' },
            { label: '7', value: '7' },
            { label: '8', value: '8' },
            { label: '9', value: '9' },
            { label: '10', value: '10' },
            { label: '11', value: '11' },
            { label: '12', value: '12' },
            { label: '13', value: '13' },
            { label: '14', value: '14' },
            { label: '15', value: '15' }
        ],
        amcDurationOptions: [
            { label: '1', value: '1' },
            { label: '2', value: '2' },
            { label: '3', value: '3' },
            { label: '4', value: '4' },
            { label: '5', value: '5' },
            { label: '6', value: '6' },
            { label: '7', value: '7' },
            { label: '8', value: '8' },
            { label: '9', value: '9' },
            { label: '10', value: '10' },
            { label: '11', value: '11' },
            { label: '12', value: '12' },
            { label: '13', value: '13' },
            { label: '14', value: '14' },
            { label: '15', value: '15' }
        ],
        quoteId: '',
        currencyIsoCode: '',
        checkListRefrence: '',
        orderTo: '',
        serviceIncharge: '',
        branch: '',
        region: '',
        customerCompany: '',
        poRefrence: '',
        quoteRefrence: '',
        typeOfOrder: '',
        customerType: '',
        emdSubmitted: '',
        valueOfEmd: 0,
        ddNumber: '',
        dateOfDD: '',
        emdCollectiondate: '',
        bgSubmitted: '',
        valueOfBg: 0,
        bgcollectiontarget: '',
        customerBillAdd: '',
        customerShipAdd: '',
        customerBillGst: '',
        customerShipGst: '',
        endUserName: '',
        endUserDepartment: '',
        endUserEmail: '',
        endUserContact: '',
        contactPersonName: '',
        contactPersonDepartment: '',
        contactPersonEmail: '',
        contactPersonContact: '',
        poTermsValue: '',
        freightForwarderName: '',
        freightForwarderAddress: '',
        freightForwarderContactName: '',
        freightForwarderContactEmail: '',
        freightForwarderContactNumber: '',
        portOfDestinationValue: '',
        insuranceTermsValue: '',
        modeOfShipment: '',
        paymentTerm: '',
        cadTerm:'',
        FreeofCostSupplyIncluded:'',
        expectedDeliveryDateValue: '',
        epcgLicenseValue: '',
        eucRequiredValue: '',
        bankNameValue: '',
        bankIfscCodeValue: '',
        bankBranchNameValue: '',
        bankSwiftCodeValue: '',
        bankAccountNoValue: '',
        bankAddressValue: '',
        bankEmailIdValue: '',
        bankNameValuePO: '',
        bankIfscCodeValuePO: '',
        bankBranchNameValuePO: '',
        bankSwiftCodeValuePO: '',
        bankAccountNoValuePO: '',
        bankAddressValuePO: '',
        bankEmailIdValuePO: '',
        bankAccountHolderNameValuePO: '',
        bankAccountHolderNameValue:'',
        bankPanNoValue: '',
        bankCopyOfPanValue: '',
        isIqOqInOurScopeValue: '',
        costOfIqAndOQValue: 0,
        boqFields: [],
        boqRecords: [],
        focSuppliesRecords: [],
        subTotal1Value: 0,
        commissionPayableValue: '',
        commissionAmountValue: 0,
        installationCostValue: 0,
        additionalWarrantyValue: '',
        warrantyCostValue: 0,
        warrantyDurationValue: '',
        amcOfferedValue: '',
        amcCostValue: 0,
        amcDurationValue: '',
        pbgAsPerPoValue: '',
        pbgValue: 0,
        pbgPeriodValue: 0,
        pbgPeriodCostValue: 0,
        overAllExpenseAgainstOrderValue: 0,
        subTotalValue: 0,
        fobChargesValue: 0,
        cifChargesValue: 0,
        customDutyValue: 0,
        clearanceChargesValue: 0,
        transportChargesValue: 0,
        transportChargeValueFromBackend: 0,
        discountValue: 0,
        totalPriceValue: 0,
        gstInrDutyValue: 0,
        grandTotalValue: 0,
        poDate: '',
        checkListPreparedOnDate: '',
        shippingDocuments: '',
        specialRequest: '',
        otherPaymentTermsValue: '',
        showHideEmdDetailsSection: false,
        showEmdDetailsFields: false,
        showBgDetailsFields: false,
        showHidepaymentTermFields: false,
        showHideIsIqOqInOurScopeFields: false,
        showHideCommissionPayableFields: false,
        showHideAdditionalWarrantyFields: false,
        showHideAmcOfferedFields: false,
        showHidePbgPoFields: false,
        showHideFcFields: false,
        showHideCbwFields: false,
        showHideInrFields: false,
        showHidePoTermsForFob: false,
        showHidePoTermsForCip: false,
        showHidePoTermsForInr: false,
        showHidePoTermsForExWorks: false,
        showHidePoTermsForCif: false,
        showHidePoTermsForFobOrExWorks: false,
        showHideOtherPaymentTerms: false,
        showpoTermsOptionsForFC: false,
        isTransportChange: false,
        showCadTerms: false,
        showFreeCostTable: false
    };
    @wire(getData, { recordId: '$recordId', boqSectionTableFieldSetApiName: 'Order_Checklist_BOQ_Fields', orderProductObjectApiName: 'OrderItem' })
    wiredData(result) {
        this.wiredResponse = result;
        this.dataWrapper.boqFields = [];
        this.dataWrapper.boqRecords = [];
        this.dataWrapper.focSuppliesRecords = [];
        if (result.data) {
            if (result.data.response.isSuccess) {
                console.log('result.data.response on load--------->', result.data);
                if (!(this.isCheckEmpty(this.getValue(result.data.orderRecord[0], 'CurrencyIsoCode')))) {
                    this.dataWrapper.currencyIsoCode = this.getValue(result.data.orderRecord[0], 'CurrencyIsoCode');
                }
                if (!(this.isCheckEmpty(this.getValue(result.data.orderRecord[0], 'Checklist_Reference__c')))) {
                    this.dataWrapper.checkListRefrence = this.getValue(result.data.orderRecord[0], 'Checklist_Reference__c');
                }
                if (!(this.isCheckEmpty(this.getValue(result.data.orderRecord[0], 'Order_To__c')))) {
                    this.dataWrapper.orderTo = this.getValue(result.data.orderRecord[0], 'Order_To__c');
                }
                if (!(this.isCheckEmpty(this.getValue(result.data.orderRecord[0], 'Owner').Name))) {
                    this.dataWrapper.serviceIncharge = this.getValue(result.data.orderRecord[0], 'Owner').Name;
                }
                if (!(this.isCheckEmpty(this.getValue(result.data.orderRecord[0], 'CreatedDate')))) {
                    this.dataWrapper.checkListPreparedOnDate = this.getValue(result.data.orderRecord[0], 'CreatedDate');
                }
                if (!(this.isCheckEmpty(this.getValue(result.data.orderRecord[0], 'Branch__c')))) {
                    this.dataWrapper.branch = this.getValue(result.data.orderRecord[0], 'Branch__c');
                }
                if (!(this.isCheckEmpty(this.getValue(result.data.orderRecord[0], 'Region__c')))) {
                    this.dataWrapper.region = this.getValue(result.data.orderRecord[0], 'Region__c');
                }
                if (!(this.isCheckEmpty(this.getValue(result.data.orderRecord[0], 'Account').Name))) {
                    this.dataWrapper.customerCompany = this.getValue(result.data.orderRecord[0], 'Account').Name;
                }
                if (!(this.isCheckEmpty(this.getValue(result.data.orderRecord[0], 'PoNumber')))) {
                    this.dataWrapper.poRefrence = this.getValue(result.data.orderRecord[0], 'PoNumber');
                }
                if (!(this.isCheckEmpty(this.getValue(result.data.orderRecord[0], 'Account').Account_Type__c))) {
                    this.dataWrapper.customerType = this.getValue(result.data.orderRecord[0], 'Account').Account_Type__c;
                }
                if (!(this.isCheckEmpty(this.getValue(result.data.orderRecord[0], 'EMD_Submitted__c')))) {
                    this.dataWrapper.emdSubmitted = this.getValue(result.data.orderRecord[0], 'EMD_Submitted__c');
                }
                if (!(this.isCheckEmpty(this.getValue(result.data.orderRecord[0], 'Value_of_EMD__c')))) {
                    this.dataWrapper.valueOfEmd = this.getValue(result.data.orderRecord[0], 'Value_of_EMD__c');
                }
                if (!(this.isCheckEmpty(this.getValue(result.data.orderRecord[0], 'DD_No__c')))) {
                    this.dataWrapper.ddNumber = this.getValue(result.data.orderRecord[0], 'DD_No__c');
                }
                if (!(this.isCheckEmpty(this.getValue(result.data.orderRecord[0], 'Date_of_DD__c')))) {
                    this.dataWrapper.dateOfDD = this.getValue(result.data.orderRecord[0], 'Date_of_DD__c');
                }
                if (!(this.isCheckEmpty(this.getValue(result.data.orderRecord[0], 'EMD_Collection_target_date__c')))) {
                    this.dataWrapper.emdCollectiondate = this.getValue(result.data.orderRecord[0], 'EMD_Collection_target_date__c');
                }
                if (!(this.isCheckEmpty(this.getValue(result.data.orderRecord[0], 'BG_submitted__c')))) {
                    this.dataWrapper.bgSubmitted = this.getValue(result.data.orderRecord[0], 'BG_submitted__c');
                }
                if (!(this.isCheckEmpty(this.getValue(result.data.orderRecord[0], 'BG_Value__c')))) {
                    this.dataWrapper.valueOfBg = this.getValue(result.data.orderRecord[0], 'BG_Value__c');
                }
                if (!(this.isCheckEmpty(this.getValue(result.data.orderRecord[0], 'BG_Collection_target_date__c')))) {
                    this.dataWrapper.bgcollectiontarget = this.getValue(result.data.orderRecord[0], 'BG_Collection_target_date__c');
                }
                if (!(this.isCheckEmpty(this.getValue(result.data.orderRecord[0], 'BillingAddress')))) {
                    let customerBillingAddress = [];
                    if (!(this.isCheckEmpty(this.getValue(result.data.orderRecord[0], 'BillingAddress').street))) {
                        customerBillingAddress.push(this.getValue(result.data.orderRecord[0], 'BillingAddress').street);
                    }
                    if (!(this.isCheckEmpty(this.getValue(result.data.orderRecord[0], 'BillingAddress').city))) {
                        customerBillingAddress.push(this.getValue(result.data.orderRecord[0], 'BillingAddress').city);
                    }
                    if (!(this.isCheckEmpty(this.getValue(result.data.orderRecord[0], 'BillingAddress').state))) {
                        customerBillingAddress.push(this.getValue(result.data.orderRecord[0], 'BillingAddress').state);
                    }
                    if (!(this.isCheckEmpty(this.getValue(result.data.orderRecord[0], 'BillingAddress').country))) {
                        customerBillingAddress.push(this.getValue(result.data.orderRecord[0], 'BillingAddress').country);
                    }
                    if (!(this.isCheckEmpty(this.getValue(result.data.orderRecord[0], 'BillingAddress').postalCode))) {
                        customerBillingAddress.push(this.getValue(result.data.orderRecord[0], 'BillingAddress').postalCode);
                    }
                    if (!(this.isCheckEmpty(customerBillingAddress))) {
                        if (customerBillingAddress.length > 1) {
                            this.dataWrapper.customerBillAdd = customerBillingAddress.join(' ,');
                        } else {
                            this.dataWrapper.customerBillAdd = customerBillingAddress[0];
                        }
                    }
                }
                if (!(this.isCheckEmpty(this.getValue(result.data.orderRecord[0], 'ShippingAddress')))) {
                    let customerShippingAddress = [];
                    if (!(this.isCheckEmpty(this.getValue(result.data.orderRecord[0], 'ShippingAddress').street))) {
                        customerShippingAddress.push(this.getValue(result.data.orderRecord[0], 'ShippingAddress').street);
                    }
                    if (!(this.isCheckEmpty(this.getValue(result.data.orderRecord[0], 'ShippingAddress').city))) {
                        customerShippingAddress.push(this.getValue(result.data.orderRecord[0], 'ShippingAddress').city);
                    }
                    if (!(this.isCheckEmpty(this.getValue(result.data.orderRecord[0], 'ShippingAddress').state))) {
                        customerShippingAddress.push(this.getValue(result.data.orderRecord[0], 'ShippingAddress').state);
                    }
                    if (!(this.isCheckEmpty(this.getValue(result.data.orderRecord[0], 'ShippingAddress').country))) {
                        customerShippingAddress.push(this.getValue(result.data.orderRecord[0], 'ShippingAddress').country);
                    }
                    if (!(this.isCheckEmpty(this.getValue(result.data.orderRecord[0], 'ShippingAddress').postalCode))) {
                        customerShippingAddress.push(this.getValue(result.data.orderRecord[0], 'ShippingAddress').postalCode);
                    }
                    if (!(this.isCheckEmpty(customerShippingAddress))) {
                        if (customerShippingAddress.length > 1) {
                            this.dataWrapper.customerShipAdd = customerShippingAddress.join(' ,');
                        } else {
                            this.dataWrapper.customerShipAdd = customerShippingAddress[0];
                        }
                    }
                }
                if (!(this.isCheckEmpty(this.getValue(result.data.orderRecord[0], 'Other_Payment_Terms__c')))) {
                    this.dataWrapper.otherPaymentTermsValue = this.getValue(result.data.orderRecord[0], 'Other_Payment_Terms__c');
                }
                if (!(this.isCheckEmpty(this.getValue(result.data.orderRecord[0], 'List_of_Shipping_Documents__c')))) {
                    this.dataWrapper.shippingDocuments = this.getValue(result.data.orderRecord[0], 'List_of_Shipping_Documents__c');
                }
                if (!(this.isCheckEmpty(this.getValue(result.data.orderRecord[0], 'Special_Request__c')))) {
                    this.dataWrapper.specialRequest = this.getValue(result.data.orderRecord[0], 'Special_Request__c');
                }
                if (!(this.isCheckEmpty(this.getValue(result.data.orderRecord[0], 'PoDate')))) {
                    this.dataWrapper.poDate = this.getValue(result.data.orderRecord[0], 'PoDate');
                }
                if (!(this.isCheckEmpty(this.getValue(result.data.orderRecord[0], 'Bill_to_GST__c')))) {
                    this.dataWrapper.customerBillGst = this.getValue(result.data.orderRecord[0], 'Bill_to_GST__c');
                }
                if (!(this.isCheckEmpty(this.getValue(result.data.orderRecord[0], 'Ship_to_GST__c')))) {
                    this.dataWrapper.customerShipGst = this.getValue(result.data.orderRecord[0], 'Ship_to_GST__c');
                }
                const _qc = this.getValue(result.data.orderRecord[0], 'Quote,Contact') || {};
                const _contactFullName = [_qc.FirstName, _qc.LastName].filter(n => n).join(' ') || _qc.Name || '';
                const _savedEndUser = this.getValue(result.data.orderRecord[0], 'End_User_Name__c') || '';
                const _savedContactPerson = this.getValue(result.data.orderRecord[0], 'Contact_person_Name__c') || '';
                this.dataWrapper.endUserName = (!this.isCheckEmpty(_contactFullName) && (this.isCheckEmpty(_savedEndUser) || _savedEndUser.trim() === (_qc.LastName || '').trim())) ? _contactFullName : _savedEndUser;
                this.dataWrapper.contactPersonName = (!this.isCheckEmpty(_contactFullName) && (this.isCheckEmpty(_savedContactPerson) || _savedContactPerson.trim() === (_qc.LastName || '').trim())) ? _contactFullName : _savedContactPerson;
                if (!(this.isCheckEmpty(this.getValue(result.data.orderRecord[0], 'End_User_Department__c')))) {
                    this.dataWrapper.endUserDepartment = this.getValue(result.data.orderRecord[0], 'End_User_Department__c');
                }
                if (!(this.isCheckEmpty(this.getValue(result.data.orderRecord[0], 'Contact_person_Department__c')))) {
                    this.dataWrapper.contactPersonDepartment = this.getValue(result.data.orderRecord[0], 'Contact_person_Department__c');
                }
                if (!(this.isCheckEmpty(this.getValue(result.data.orderRecord[0], 'End_User_Email__c')))) {
                    this.dataWrapper.endUserEmail = this.getValue(result.data.orderRecord[0], 'End_User_Email__c');
                }
                if (!(this.isCheckEmpty(this.getValue(result.data.orderRecord[0], 'Contact_person_Email__c')))) {
                    this.dataWrapper.contactPersonEmail = this.getValue(result.data.orderRecord[0], 'Contact_person_Email__c');
                }
                if (!(this.isCheckEmpty(this.getValue(result.data.orderRecord[0], 'End_User_Contact_Number__c')))) {
                    this.dataWrapper.endUserContact = this.getValue(result.data.orderRecord[0], 'End_User_Contact_Number__c');
                }
                if (!(this.isCheckEmpty(this.getValue(result.data.orderRecord[0], 'Contact_person_Contact__c')))) {
                    this.dataWrapper.contactPersonContact = this.getValue(result.data.orderRecord[0], 'Contact_person_Contact__c');
                }

                if (!(this.isCheckEmpty(this.getValue(result.data.orderRecord[0], 'PO_Terms__c')))) {
                    this.dataWrapper.poTermsValue = this.getValue(result.data.orderRecord[0], 'PO_Terms__c');
                }
                if (!(this.isCheckEmpty(this.getValue(result.data.orderRecord[0], 'Freight_Forwarder_Name__c')))) {
                    this.dataWrapper.freightForwarderName = this.getValue(result.data.orderRecord[0], 'Freight_Forwarder_Name__c');
                }
                if (!(this.isCheckEmpty(this.getValue(result.data.orderRecord[0], 'Freight_Forwarder_Address__c')))) {
                    this.dataWrapper.freightForwarderAddress = this.getValue(result.data.orderRecord[0], 'Freight_Forwarder_Address__c');
                }
                if (!(this.isCheckEmpty(this.getValue(result.data.orderRecord[0], 'Freight_Forwarder_Contact_Name__c')))) {
                    this.dataWrapper.freightForwarderContactName = this.getValue(result.data.orderRecord[0], 'Freight_Forwarder_Contact_Name__c');
                }
                if (!(this.isCheckEmpty(this.getValue(result.data.orderRecord[0], 'Freight_Forwarder_Contact_Email_ID__c')))) {
                    this.dataWrapper.freightForwarderContactEmail = this.getValue(result.data.orderRecord[0], 'Freight_Forwarder_Contact_Email_ID__c');
                }
                if (!(this.isCheckEmpty(this.getValue(result.data.orderRecord[0], 'Freight_Forwarder_Contact_Number__c')))) {
                    this.dataWrapper.freightForwarderContactNumber = this.getValue(result.data.orderRecord[0], 'Freight_Forwarder_Contact_Number__c');
                }
                if (!(this.isCheckEmpty(this.getValue(result.data.orderRecord[0], 'Port_of_Destination__c')))) {
                    this.dataWrapper.portOfDestinationValue = this.getValue(result.data.orderRecord[0], 'Port_of_Destination__c');
                }
                if (!(this.isCheckEmpty(this.getValue(result.data.orderRecord[0], 'Insurance__c')))) {
                    this.dataWrapper.insuranceTermsValue = this.getValue(result.data.orderRecord[0], 'Insurance__c');
                }
                if (!(this.isCheckEmpty(this.getValue(result.data.orderRecord[0], 'Mode_of_Shipment__c')))) {
                    this.dataWrapper.modeOfShipment = this.getValue(result.data.orderRecord[0], 'Mode_of_Shipment__c');
                }
                if (!(this.isCheckEmpty(this.getValue(result.data.orderRecord[0], 'Payment_Terms__c')))) {
                    this.dataWrapper.paymentTerm = this.getValue(result.data.orderRecord[0], 'Payment_Terms__c');
                }
                if (!(this.isCheckEmpty(this.getValue(result.data.orderRecord[0], 'CADTerms__c')))) {
                    this.dataWrapper.cadTerm = this.getValue(result.data.orderRecord[0], 'CADTerms__c');
                }
                if (!(this.isCheckEmpty(this.getValue(result.data.orderRecord[0], 'FreeOfCostSupplyIncluded__c')))) {
                    this.dataWrapper.FreeofCostSupplyIncluded = this.getValue(result.data.orderRecord[0], 'FreeOfCostSupplyIncluded__c');
                }
                if (!(this.isCheckEmpty(this.getValue(result.data.orderRecord[0], 'Expected_Delivery_Date__c')))) {
                    this.dataWrapper.expectedDeliveryDateValue = this.getValue(result.data.orderRecord[0], 'Expected_Delivery_Date__c');
                }
                if (!(this.isCheckEmpty(this.getValue(result.data.orderRecord[0], 'EPCG_Licence__c')))) {
                    this.dataWrapper.epcgLicenseValue = this.getValue(result.data.orderRecord[0], 'EPCG_Licence__c');
                }
                if (!(this.isCheckEmpty(this.getValue(result.data.orderRecord[0], 'End_User_Certificate__c')))) {
                    this.dataWrapper.eucRequiredValue = this.getValue(result.data.orderRecord[0], 'End_User_Certificate__c');
                }
                if (!(this.isCheckEmpty(this.getValue(result.data.orderRecord[0], 'Bank_Name__c')))) {
                    this.dataWrapper.bankNameValue = this.getValue(result.data.orderRecord[0], 'Bank_Name__c');
                }
                if (!(this.isCheckEmpty(this.getValue(result.data.orderRecord[0], 'IFSC_Code__c')))) {
                    this.dataWrapper.bankIfscCodeValue = this.getValue(result.data.orderRecord[0], 'IFSC_Code__c');
                }
                if (!(this.isCheckEmpty(this.getValue(result.data.orderRecord[0], 'Branch_Name__c')))) {
                    this.dataWrapper.bankBranchNameValue = this.getValue(result.data.orderRecord[0], 'Branch_Name__c');
                }
                if (!(this.isCheckEmpty(this.getValue(result.data.orderRecord[0], 'SWIFT_CODE__c')))) {
                    this.dataWrapper.bankSwiftCodeValue = this.getValue(result.data.orderRecord[0], 'SWIFT_CODE__c');
                }
                if (!(this.isCheckEmpty(this.getValue(result.data.orderRecord[0], 'Account_Number__c')))) {
                    this.dataWrapper.bankAccountNoValue = this.getValue(result.data.orderRecord[0], 'Account_Number__c');
                }
                if (!(this.isCheckEmpty(this.getValue(result.data.orderRecord[0], 'BankAddress__c')))) {
                    this.dataWrapper.bankAddressValue = this.getValue(result.data.orderRecord[0], 'BankAddress__c');
                }
                
                if (!(this.isCheckEmpty(this.getValue(result.data.orderRecord[0], 'Email_ID__c')))) {
                    this.dataWrapper.bankEmailIdValue = this.getValue(result.data.orderRecord[0], 'Email_ID__c');
                }
                if (!(this.isCheckEmpty(this.getValue(result.data.orderRecord[0], 'Bank_Name_PO__c')))) {
                    this.dataWrapper.bankNameValuePO = this.getValue(result.data.orderRecord[0], 'Bank_Name_PO__c');
                }
                if (!(this.isCheckEmpty(this.getValue(result.data.orderRecord[0], 'IFSC_Code_PO__c')))) {
                    this.dataWrapper.bankIfscCodeValuePO = this.getValue(result.data.orderRecord[0], 'IFSC_Code_PO__c');
                }
                if (!(this.isCheckEmpty(this.getValue(result.data.orderRecord[0], 'Branch_Name_PO__c')))) {
                    this.dataWrapper.bankBranchNameValuePO = this.getValue(result.data.orderRecord[0], 'Branch_Name_PO__c');
                }
                if (!(this.isCheckEmpty(this.getValue(result.data.orderRecord[0], 'Swift_Code_PO__c')))) {
                    this.dataWrapper.bankSwiftCodeValuePO = this.getValue(result.data.orderRecord[0], 'Swift_Code_PO__c');
                }
                if (!(this.isCheckEmpty(this.getValue(result.data.orderRecord[0], 'Account_Number_PO__c')))) {
                    this.dataWrapper.bankAccountNoValuePO = this.getValue(result.data.orderRecord[0], 'Account_Number_PO__c');
                }
                if (!(this.isCheckEmpty(this.getValue(result.data.orderRecord[0], 'Bank_Address_PO__c')))) {
                    this.dataWrapper.bankAddressValuePO = this.getValue(result.data.orderRecord[0], 'Bank_Address_PO__c');
                }
                if (!(this.isCheckEmpty(this.getValue(result.data.orderRecord[0], 'Banker_EmailID_PO__c')))) {
                    this.dataWrapper.bankEmailIdValuePO = this.getValue(result.data.orderRecord[0], 'Banker_EmailID_PO__c');
                }
                if (!(this.isCheckEmpty(this.getValue(result.data.orderRecord[0], 'Account_Holder_Name__c')))) {
                    this.dataWrapper.bankAccountHolderNameValue = this.getValue(result.data.orderRecord[0], 'Account_Holder_Name__c');
                }
                if (!(this.isCheckEmpty(this.getValue(result.data.orderRecord[0], 'PAN_Number__c')))) {
                    this.dataWrapper.bankPanNoValue = this.getValue(result.data.orderRecord[0], 'PAN_Number__c');
                }
                if (!(this.isCheckEmpty(this.getValue(result.data.orderRecord[0], 'Copy_of_the_PAN_Attached__c')))) {
                    this.dataWrapper.bankCopyOfPanValue = this.getValue(result.data.orderRecord[0], 'Copy_of_the_PAN_Attached__c');
                }
                if (result.data.orderRecord[0].Is_IQ_OQ_in_our_scope__c) {
                    this.dataWrapper.isIqOqInOurScopeValue = this.getValue(result.data.orderRecord[0], 'Is_IQ_OQ_in_our_scope__c');
                } else {
                    if (!(this.isCheckEmpty(this.getValue(result.data.orderRecord[0], 'Quote').IQ_OQ__c))) {
                        this.dataWrapper.isIqOqInOurScopeValue = this.getValue(result.data.orderRecord[0], 'Quote').IQ_OQ__c;
                    }
                }
                if (!(this.isCheckEmpty(this.getValue(result.data.orderRecord[0], 'QuoteId')))) {
                    this.dataWrapper.quoteId = this.getValue(result.data.orderRecord[0], 'QuoteId');
                    if (!(this.isCheckEmpty(this.getValue(result.data.orderRecord[0], 'Quote').QuoteNumber))) {
                        this.dataWrapper.quoteRefrence = this.getValue(result.data.orderRecord[0], 'Quote').Quote_Number__c;

                    }
                    if (!(this.isCheckEmpty(this.getValue(result.data.orderRecord[0], 'Quote').Quotation_Type__c))) {
                        this.dataWrapper.typeOfOrder = this.getValue(result.data.orderRecord[0], 'Quote').Quotation_Type__c;
                    }
                }
                if (!(this.isCheckEmpty(this.getValue(result.data.orderRecord[0], 'Cost_Of_IQ_OQ__c')))) {
                    this.dataWrapper.costOfIqAndOQValue = this.getValue(result.data.orderRecord[0], 'Cost_Of_IQ_OQ__c');
                }
                if (!(this.isCheckEmpty(this.getValue(result.data.orderRecord[0], 'Commission_Payable__c')))) {
                    this.dataWrapper.commissionPayableValue = this.getValue(result.data.orderRecord[0], 'Commission_Payable__c');
                }
                if (!(this.isCheckEmpty(this.getValue(result.data.orderRecord[0], 'Commission_Amount__c')))) {
                    this.dataWrapper.commissionAmountValue = this.getValue(result.data.orderRecord[0], 'Commission_Amount__c');
                }
                if (!(this.isCheckEmpty(this.getValue(result.data.orderRecord[0], 'Installation_costs__c')))) {
                    this.dataWrapper.installationCostValue = this.getValue(result.data.orderRecord[0], 'Installation_costs__c');
                }
                if (!(this.isCheckEmpty(this.getValue(result.data.orderRecord[0], 'Additional_Warranty__c')))) {
                    this.dataWrapper.additionalWarrantyValue = this.getValue(result.data.orderRecord[0], 'Additional_Warranty__c');
                }
                if (!(this.isCheckEmpty(this.getValue(result.data.orderRecord[0], 'Additional_Warranty_Duration__c')))) {
                    this.dataWrapper.warrantyDurationValue = this.getValue(result.data.orderRecord[0], 'Additional_Warranty_Duration__c').toString();
                }
                if (!(this.isCheckEmpty(this.getValue(result.data.orderRecord[0], 'Warranty_Cost__c')))) {
                    this.dataWrapper.warrantyCostValue = this.getValue(result.data.orderRecord[0], 'Warranty_Cost__c');
                }
                if (!(this.isCheckEmpty(this.getValue(result.data.orderRecord[0], 'AMC_offered_to_the_customer__c')))) {
                    this.dataWrapper.amcOfferedValue = this.getValue(result.data.orderRecord[0], 'AMC_offered_to_the_customer__c');
                }
                if (!(this.isCheckEmpty(this.getValue(result.data.orderRecord[0], 'AMC_Duration__c')))) {
                    this.dataWrapper.amcDurationValue = this.getValue(result.data.orderRecord[0], 'AMC_Duration__c').toString();
                }
                if (!(this.isCheckEmpty(this.getValue(result.data.orderRecord[0], 'AMC_Cost__c')))) {
                    this.dataWrapper.amcCostValue = this.getValue(result.data.orderRecord[0], 'AMC_Cost__c');
                }
                if (!(this.isCheckEmpty(this.getValue(result.data.orderRecord[0], 'PBG__c')))) {
                    this.dataWrapper.pbgAsPerPoValue = this.getValue(result.data.orderRecord[0], 'PBG__c');
                }
                if (!(this.isCheckEmpty(this.getValue(result.data.orderRecord[0], 'Value_of_PBG__c')))) {
                    this.dataWrapper.pbgValue = this.getValue(result.data.orderRecord[0], 'Value_of_PBG__c');
                }
                if (!(this.isCheckEmpty(this.getValue(result.data.orderRecord[0], 'Period_of_PBG__c')))) {
                    this.dataWrapper.pbgPeriodValue = this.getValue(result.data.orderRecord[0], 'Period_of_PBG__c');
                }
                if (!(this.isCheckEmpty(this.getValue(result.data.orderRecord[0], 'Cost_of_PBG__c')))) {
                    this.dataWrapper.pbgPeriodCostValue = this.getValue(result.data.orderRecord[0], 'Cost_of_PBG__c');
                }
                if (!(this.isCheckEmpty(this.getValue(result.data.orderRecord[0], 'Overall_Expenses__c')))) {
                    this.dataWrapper.overAllExpenseAgainstOrderValue = this.getValue(result.data.orderRecord[0], 'Overall_Expenses__c');
                }
                if (!(this.isCheckEmpty(this.getValue(result.data.orderRecord[0], 'FOB_Charges__c')))) {
                    this.dataWrapper.fobChargesValue = this.getValue(result.data.orderRecord[0], 'FOB_Charges__c');
                }
                if (!(this.isCheckEmpty(this.getValue(result.data.orderRecord[0], 'CIF_Charges__c')))) {
                    this.dataWrapper.cifChargesValue = this.getValue(result.data.orderRecord[0], 'CIF_Charges__c');
                }
                if (!(this.isCheckEmpty(this.getValue(result.data.orderRecord[0], 'Customs_Duty_Charges__c')))) {
                    this.dataWrapper.customDutyValue = this.getValue(result.data.orderRecord[0], 'Customs_Duty_Charges__c');
                }
                if (!(this.isCheckEmpty(this.getValue(result.data.orderRecord[0], 'Clearance_Charges__c')))) {
                    this.dataWrapper.clearanceChargesValue = this.getValue(result.data.orderRecord[0], 'Clearance_Charges__c');
                }
                if (!(this.isCheckEmpty(this.getValue(result.data.orderRecord[0], 'Transporation_Charges__c')))) {
                    this.dataWrapper.transportChargesValue = this.getValue(result.data.orderRecord[0], 'Transporation_Charges__c');
                    this.dataWrapper.transportChargeValueFromBackend = this.getValue(result.data.orderRecord[0], 'Transporation_Charges__c');
                }
                if (!(this.isCheckEmpty(this.getValue(result.data.orderRecord[0], 'SubTotal__c')))) {
                    this.dataWrapper.subTotalValue = this.getValue(result.data.orderRecord[0], 'SubTotal__c');
                }
                if (!(this.isCheckEmpty(this.getValue(result.data.orderRecord[0], 'Discount__c')))) {
                    this.dataWrapper.discountValue = this.getValue(result.data.orderRecord[0], 'Discount__c');
                }
                if (!(this.isCheckEmpty(this.getValue(result.data.orderRecord[0], 'TotalPrice__c')))) {
                    this.dataWrapper.totalPriceValue = this.getValue(result.data.orderRecord[0], 'TotalPrice__c');
                }
                if (!(this.isCheckEmpty(this.getValue(result.data.orderRecord[0], 'Total_GST__c')))) {
                    this.dataWrapper.gstInrDutyValue = this.getValue(result.data.orderRecord[0], 'Total_GST__c');
                }
                if (!(this.isCheckEmpty(this.getValue(result.data.orderRecord[0], 'GrandTotal__c')))) {
                    this.dataWrapper.grandTotalValue = this.getValue(result.data.orderRecord[0], 'GrandTotal__c');
                }
                if (!(this.isCheckEmpty(result.data.listOfBoqSectionFields))) {
                    this.dataWrapper.boqFields = result.data.listOfBoqSectionFields;
                    if (!(this.isCheckEmpty(result.data.orderProductRecords))) {
                        this.dataWrapper.boqRecords = result.data.orderProductRecords;
                    }
                }
                if (!(this.isCheckEmpty(result.data.focProductRecords))) {
                    result.data.focProductRecords.map((record) => {
                        this.dataWrapper.focSuppliesRecords.push({
                            srNo: 1,
                            recordId: record.Id,
                            productBrand: record.Brand__c,
                            productDescription: record.Description__c,
                            quantity: record.Quantity__c,
                            value: record.Value__c,
                            vendorQuoteAttached: record.Vendor_Quote_Attached_Status__c,
                            canAdd: false,
                            canDelete: true
                        })
                    });
                    if (!(this.isCheckEmpty(this.getValue(result.data.orderRecord[0], 'Sub_Total_1__c')))) {
                        this.dataWrapper.subTotal1Value = this.getValue(result.data.orderRecord[0], 'Sub_Total_1__c');
                    }
                    this.showHideAddButtonAndIndexingChange();
                } else {
                    this.handleAddRowClick();
                }
                this.checkValidationFields.forEach(everyValidation => {
                    this.validateValidationsForOrder(everyValidation);
                })
            }
        } else if (result.error) {
            console.log('Error:', result.error);
        }
    }
    // connectedCallback() {
    //     const newDate = new Date();
    //     this.todayDate = newDate.toString();
    //     var today = new Date();
    //     this.date = today.toISOString();
    //     var last = new Date(new Date().getFullYear(), 11, 32);
    //     var date1 = last.toISOString();
    // }
    checkValidationFields = ['branch', 'region', 'typeOfOrder', 'customerType', 'emdSubmitted', 'bgSubmitted', 'poTermsValue', 'portOfDestinationValue', 'insuranceTermsValue', 'modeOfShipment','FreeofCostSupplyIncluded',
        'paymentTerm', 'epcgLicenseValue', 'eucRequiredValue', 'isIqOqInOurScopeValue', 'vendorQuoteAttached', 'commissionPayableValue', 'bankCopyOfPanValue', 'additionalWarrantyValue', 'amcOfferedValue', 'pbgAsPerPoValue', 'subTotalValue'];
    validateValidationsForOrder(field) {
        switch (field) {
            case 'serviceIncharge':
                this.handleUpperCaseChange(field);
                this.handleSpaceRemoveChange(field);
                break;
            case 'customerCompany':
                this.handleUpperCaseChange(field);
                break;
            case 'branch':
                this.handleBranchChange(field);
                break;
            case 'poRefrence':
                this.handleUpperCaseChange(field);
                break;
            case 'quoteRefrence':
                this.handleUpperCaseChange(field);
                break;
            case 'customerType':
                this.handleTypeOfCustomerChange(field);
                break;
            case 'emdSubmitted':
                this.handleEmdSubmittedChange(field);
                break;
            case 'ddNumber':
                this.handleSpaceRemoveChange(field);
                break;
            case 'bgSubmitted':
                this.handleBgSubmittedChange(field);
                break;
            case 'customerBillGst':
                this.handleUpperCaseChange(field);
                this.handleSpaceRemoveChange(field);
                break;
            case 'customerShipGst':
                this.handleUpperCaseChange(field);
                this.handleSpaceRemoveChange(field);
                break;
            case 'endUserName':
                this.handleUpperCaseChange(field);
                break;
            case 'contactPersonName':
                this.handleUpperCaseChange(field);
                break;
            case 'endUserDepartment':
                this.handleUpperCaseChange(field);
                break;
            case 'contactPersonDepartment':
                this.handleUpperCaseChange(field);
                break;
            case 'typeOfOrder':
                this.handleTypeOfOrderChange(field);
                // this.handleGrandTotalChange();
                break;
            case 'fobChargesValue':
                if (this.isCheckEmpty(this.dataWrapper.fobChargesValue)) {
                    this.dataWrapper.fobChargesValue = 0;
                }
                // this.handleGrandTotalChange();
                break;
            case 'cifChargesValue':
                if (this.isCheckEmpty(this.dataWrapper.cifChargesValue)) {
                    this.dataWrapper.cifChargesValue = 0;
                }
                // this.handleGrandTotalChange();
                break;
            case 'customDutyValue':
                if (this.isCheckEmpty(this.dataWrapper.customDutyValue)) {
                    this.dataWrapper.customDutyValue = 0;
                }
                // this.handleGrandTotalChange();
                break;
            case 'clearanceChargesValue':
                if (this.isCheckEmpty(this.dataWrapper.clearanceChargesValue)) {
                    this.dataWrapper.clearanceChargesValue = 0;
                }
                // this.handleGrandTotalChange();
                break;
            case 'transportChargesValue':
                if (this.isCheckEmpty(this.dataWrapper.transportChargesValue)) {
                    this.dataWrapper.transportChargesValue = 0;
                }
                // this.handleGrandTotalChange();
                this.handleOverAllExpensesChange();
                break;
            case 'gstInrDutyValue':
                if (this.isCheckEmpty(this.dataWrapper.gstInrDutyValue)) {
                    this.dataWrapper.gstInrDutyValue = 0;
                }
                // this.handleGrandTotalChange();
                break;
            case 'subTotalValue':
                this.handleSubTotalChange();
                // this.handleGrandTotalChange();
                this.handleOverAllExpensesChange();
                break;
            case 'poTermsValue':
                this.handlePoTermsChange(field);
                break;
            case 'paymentTerm':
                this.handlePaymentTermsChange(field);
                break;
            case 'FreeofCostSupplyIncluded':
                this.handlFfreeOfCostIncludedChange(field);
                break;
            case 'isIqOqInOurScopeValue':
                this.handleIqOqScopeValueChange(field);
                this.handleOverAllExpensesChange();
                break;
            case 'costOfIqAndOQValue':
                if (this.isCheckEmpty(this.dataWrapper.costOfIqAndOQValue)) {
                    this.dataWrapper.costOfIqAndOQValue = 0;
                }
                this.handleOverAllExpensesChange();
                break;
            case 'commissionPayableValue':
                this.handleCommissionPayableChange(field);
                this.handleOverAllExpensesChange();
                break;
            case 'commissionAmountValue':
                if (this.isCheckEmpty(this.dataWrapper.commissionAmountValue)) {
                    this.dataWrapper.commissionAmountValue = 0;
                }
                this.handleOverAllExpensesChange();
                break;
            case 'installationCostValue':
                if (this.isCheckEmpty(this.dataWrapper.installationCostValue)) {
                    this.dataWrapper.installationCostValue = 0;
                }
                this.handleOverAllExpensesChange();
                break;
            case 'additionalWarrantyValue':
                this.handleSubTotalChange();
                this.handleAdditionalWarrantyChange(field);
                this.handleOverAllExpensesChange();
                break;
            case 'warrantyDurationValue':
                this.handleSubTotalChange();
                this.handleOverAllExpensesChange();
                break;
            case 'amcOfferedValue':
                this.handleSubTotalChange();
                this.handleAmcOfferedChange(field);
                this.handleOverAllExpensesChange();
                break;
            case 'amcDurationValue':
                this.handleSubTotalChange();
                this.handleOverAllExpensesChange();
                break;
            case 'pbgAsPerPoValue':
                this.handleSubTotalChange();
                // if (this.isCheckEmpty(this.dataWrapper.pbgAsPerPoValue)) {
                //     this.dataWrapper.pbgAsPerPoValue = 0;
                // }
                this.handlePbgAsPerPoChange(field);
                this.handleOverAllExpensesChange();
                break;
            case 'pbgValue':
                if (this.isCheckEmpty(this.dataWrapper.pbgValue)) {
                    this.dataWrapper.pbgValue = 0;
                }
                this.handlePbgCostChange(field);
                this.handleOverAllExpensesChange();
                break;
            case 'pbgPeriodValue':
                if (this.isCheckEmpty(this.dataWrapper.pbgPeriodValue)) {
                    this.dataWrapper.pbgPeriodValue = 0;
                }
                this.handlePbgCostChange(field);
                this.handleOverAllExpensesChange();
                break;
            default:
        }
    }
    validateValidationsForFocSupplies(rowIndex, field) {
        switch (field) {
            case 'value':
                if (this.isCheckEmpty(this.dataWrapper.focSuppliesRecords[rowIndex][field])) {
                    this.dataWrapper.focSuppliesRecords[rowIndex][field] = 0;
                }
                this.handleSubTotal1Change();
                this.handleOverAllExpensesChange();
                break;
            default:
        }
    }
    handleSubTotal1Change() {
        if (parseInt(this.dataWrapper.focSuppliesRecords.length, 10) > 0) {
            let sumOfAllRecords = 0;
            this.dataWrapper.focSuppliesRecords.map(item => {
                sumOfAllRecords = sumOfAllRecords + parseFloat(item.value, 10);
            })
            this.dataWrapper.subTotal1Value = sumOfAllRecords;
        } else {
            this.dataWrapper.subTotal1Value = 0;
        }
    }
    handleOnChange(event) {
        let field = event.currentTarget.name;
        let value = event.target.value;
        if (field == 'transportChargesValue') {
            this.dataWrapper.isTransportChange = true;
        }        else {
            this.dataWrapper.isTransportChange = false;
        }
         if (field == 'paymentTerm' && value =='CAD') {
            this.dataWrapper.showCadTerms = true;
        }
        if (field == 'paymentTerm' && value !='CAD') {
            this.dataWrapper.showCadTerms = false;
        }  
        if (field == 'FreeofCostSupplyIncluded' && value =='Yes') {
            this.dataWrapper.showFreeCostTable = true;
        }      
        if (field == 'FreeofCostSupplyIncluded' && value !='Yes') {
            this.dataWrapper.showFreeCostTable = false;
        }
        this.dataWrapper[field] = value;
        this.validateValidationsForOrder(field, value);
    }
    showHideAddButtonAndIndexingChange() {
        if (parseInt(this.dataWrapper.focSuppliesRecords.length) === 1) {
            this.dataWrapper.focSuppliesRecords[0].srNo = 1;
            this.dataWrapper.focSuppliesRecords[0].canAdd = true;
        } else if (parseInt(this.dataWrapper.focSuppliesRecords.length) > 1) {
            let index = 0;
            this.dataWrapper.focSuppliesRecords.forEach(everyRow => {
                ++index;
                everyRow.srNo = index;
                everyRow.canAdd = false;
            })
            let lastRowIndex = parseInt(this.dataWrapper.focSuppliesRecords.length, 10) - 1;
            this.dataWrapper.focSuppliesRecords[lastRowIndex].canAdd = true;
        }
    }
    handleAddRowClick() {
        this.dataWrapper.focSuppliesRecords.push({
            srNo: 1,
            recordId: '',
            productBrand: '',
            productDescription: '',
            quantity: 0,
            value: 0,
            vendorQuoteAttached: '',
            canAdd: false,
            canDelete: true
        })
        this.showHideAddButtonAndIndexingChange();
    }
    handleRecordValueChange(event) {
        let fieldName = event.currentTarget.name;
        let value = event.target.value;
        let rowIndex = event.currentTarget.dataset.rowindex;
        this.dataWrapper.focSuppliesRecords[rowIndex][fieldName] = value;
        this.validateValidationsForFocSupplies(rowIndex, fieldName);
    }
    handleDeleteRowClick(event) {
        let deletedRowIndex = event.currentTarget.dataset.rowindex;
        if (!(this.isCheckEmpty(this.dataWrapper.focSuppliesRecords[deletedRowIndex].recordId))) {
            deleteRecord({ recordId: this.dataWrapper.focSuppliesRecords[deletedRowIndex].recordId })
                .then((response) => {
                    if (response.isSuccess) {
                        this.showToast(response.body, 'Success')
                        this.dispatchEvent(new RefreshEvent());
                    } else {
                        this.showToast(response.body, 'Error')
                    }
                })
                .catch((error) => {
                    this.showToast(error.message, 'Error')
                })
        }
        this.dataWrapper.focSuppliesRecords.splice(deletedRowIndex, 1);
        if (parseInt(this.dataWrapper.focSuppliesRecords.length) > 0) {
            this.showHideAddButtonAndIndexingChange();
        } else {
            this.handleAddRowClick();
        }
        this.handleSubTotal1Change();
        this.handleOverAllExpensesChange();
    }
    saveValidationFields = ['poDate', 'bgcollectiontarget'];
    saveValidationForBlankFields = ['showHideEmdDetailsSection', 'showEmdDetailsFields', 'showBgDetailsFields', 'showHidepaymentTermFields',
        'showHideIsIqOqInOurScopeFields', 'showHideCommissionPayableFields', 'showHideAdditionalWarrantyFields', 'showHideAmcOfferedFields',
        'showHideOtherPaymentTerms', 'showHidePbgPoFields', 'showHideFcFields', 'showHideCbwFields', 'showHideInrFields', 'showHidePoTermsForFobOrExWorks', 'showHidePoTermsForCip', 'showHidePoTermsForInr',
        'orderTo', 'branch', 'poRefrence', 'poDate', 'bgSubmitted', 'customerBillAdd', 'customerShipAdd', 'customerBillGst', 'customerShipGst', 'endUserName',
        'contactPersonName', 'endUserDepartment', 'contactPersonDepartment', 'endUserEmail', 'contactPersonEmail', 'endUserContact', 'contactPersonContact',
        'poTermsValue', 'paymentTerm', 'expectedDeliveryDateValue', 'epcgLicenseValue', 'eucRequiredValue', 'commissionPayableValue',
        'additionalWarrantyValue', 'amcOfferedValue', 'pbgAsPerPoValue', 'shippingDocuments', 'specialRequest'];
    handleSave() {
        let checkMandatory = true;
        let requiredFields = this.template.querySelectorAll('lightning-input');
        if (requiredFields) {
            requiredFields.forEach((everyField) => {
                if (everyField.required && this.isCheckEmpty(everyField.value)) {
                    everyField.reportValidity();
                    everyField.focus();
                    checkMandatory = false;
                }
            })
        }
        let requiredComboFields = this.template.querySelectorAll('lightning-combobox');
        if (requiredComboFields) {
            requiredComboFields.forEach((everyField) => {
                if (everyField.required && this.isCheckEmpty(everyField.value)) {
                    everyField.reportValidity();
                    everyField.focus();
                    checkMandatory = false;
                }
            })
        }
        let requiredTextAreaFields = this.template.querySelectorAll('lightning-textarea');
        if (requiredTextAreaFields) {
            requiredTextAreaFields.forEach((everyField) => {
                if (everyField.required && this.isCheckEmpty(everyField.value)) {
                    everyField.reportValidity();
                    everyField.focus();
                    checkMandatory = false;
                }
            })
        }

        // this.saveValidationForBlankFields.forEach(everyMandatoryField => {
        //     if (checkMandatory) {
        //         if (everyMandatoryField === 'showHideEmdDetailsSection' && this.dataWrapper[everyMandatoryField]) {
        //             if (this.isCheckEmpty(this.dataWrapper.emdSubmitted)) {
        //                 checkMandatory = false;
        //             }
        //         } else if (everyMandatoryField === 'showEmdDetailsFields' && this.dataWrapper[everyMandatoryField]) {
        //             if (this.isCheckEmpty(this.dataWrapper.valueOfEmd) || this.isCheckEmpty(this.dataWrapper.ddNumber) || this.isCheckEmpty(this.dataWrapper.dateOfDD) || this.isCheckEmpty(this.dataWrapper.emdCollectiondate)) {
        //                 checkMandatory = false;
        //             }
        //         } else if (everyMandatoryField === 'showBgDetailsFields' && this.dataWrapper[everyMandatoryField]) {
        //             if (this.isCheckEmpty(this.dataWrapper.valueOfBg) || this.isCheckEmpty(this.dataWrapper.bgcollectiontarget)) {
        //                 checkMandatory = false;
        //             }
        //         } else if (everyMandatoryField === 'showHidepaymentTermFields' && this.dataWrapper[everyMandatoryField]) {
        //             if (this.isCheckEmpty(this.dataWrapper.bankNameValuePO)) {
        //                 checkMandatory = false;
        //             } else if (this.isCheckEmpty(this.dataWrapper.bankIfscCodeValuePO)) {
        //                 checkMandatory = false;
        //             } else if (this.isCheckEmpty(this.dataWrapper.bankBranchNameValuePO)) {
        //                 checkMandatory = false;
        //             } else if (this.isCheckEmpty(this.dataWrapper.bankSwiftCodeValuePO)) {
        //                 checkMandatory = false;
        //             } else if (this.isCheckEmpty(this.dataWrapper.bankAccountNoValuePO)) {
        //                 checkMandatory = false;
        //             } else if (this.isCheckEmpty(this.dataWrapper.bankAddressValuePO)) {
        //                 checkMandatory = false;
        //             } else if (this.isCheckEmpty(this.dataWrapper.bankEmailIdValuePO)) {
        //                 checkMandatory = false;
        //             }
        //         } else if (everyMandatoryField === 'showHideIsIqOqInOurScopeFields' && this.dataWrapper[everyMandatoryField]) {
        //             if (this.isCheckEmpty(this.dataWrapper.costOfIqAndOQValue)) {
        //                 checkMandatory = false;
        //             }
        //         }
        //         else if (everyMandatoryField === 'showHideCommissionPayableFields' && this.dataWrapper[everyMandatoryField]) {
        //             if (this.isCheckEmpty(this.dataWrapper.commissionAmountValue)) {
        //                 checkMandatory = false;
        //             }
        //             if (this.isCheckEmpty(this.dataWrapper.bankNameValue) || this.isCheckEmpty(this.dataWrapper.bankAccountNoValue) || this.isCheckEmpty(this.dataWrapper.bankIfscCodeValue) || this.isCheckEmpty(this.dataWrapper.bankBranchNameValue) || this.isCheckEmpty(this.dataWrapper.bankAccountHolderNameValue) || this.isCheckEmpty(this.dataWrapper.bankPanNoValue) || this.isCheckEmpty(this.dataWrapper.bankCopyOfPanValue)) {
        //                 checkMandatory = false;
        //             }
        //         } else if (everyMandatoryField === 'showHideAdditionalWarrantyFields' && this.dataWrapper[everyMandatoryField]) {
        //             if (this.isCheckEmpty(this.dataWrapper.warrantyCostValue) || this.isCheckEmpty(this.dataWrapper.warrantyDurationValue)) {
        //                 checkMandatory = false;
        //             }
        //         } else if (everyMandatoryField === 'showHideAmcOfferedFields' && this.dataWrapper[everyMandatoryField]) {
        //             if (this.isCheckEmpty(this.dataWrapper.amcCostValue) || this.isCheckEmpty(this.dataWrapper.amcDurationValue)) {
        //                 checkMandatory = false;
        //             }
        //         } else if (everyMandatoryField === 'showHidePbgPoFields' && this.dataWrapper[everyMandatoryField]) {
        //             if (this.isCheckEmpty(this.dataWrapper.pbgValue) || this.isCheckEmpty(this.dataWrapper.pbgPeriodValue) || this.isCheckEmpty(this.dataWrapper.pbgPeriodCostValue)) {
        //                 checkMandatory = false;
        //             }
        //         } else if (everyMandatoryField === 'showHideFcFields' && this.dataWrapper[everyMandatoryField]) {
        //             if (this.isCheckEmpty(this.dataWrapper.fobChargesValue) || this.isCheckEmpty(this.dataWrapper.cifChargesValue)) {
        //                 checkMandatory = false;
        //             }
        //         } else if (everyMandatoryField === 'showHideCbwFields' && this.dataWrapper[everyMandatoryField]) {
        //             if (this.isCheckEmpty(this.dataWrapper.customDutyValue) || this.isCheckEmpty(this.dataWrapper.clearanceChargesValue) || this.isCheckEmpty(this.dataWrapper.transportChargesValue) || this.isCheckEmpty(this.dataWrapper.gstInrDutyValue)) {
        //                 checkMandatory = false;
        //             }
        //         } else if (everyMandatoryField === 'showHideInrFields' && this.dataWrapper[everyMandatoryField]) {
        //             if (this.isCheckEmpty(this.dataWrapper.transportChargesValue) || this.isCheckEmpty(this.dataWrapper.gstInrDutyValue)) {
        //                 checkMandatory = false;
        //             }
        //         } else if (everyMandatoryField === 'showHidePoTermsForFobOrExWorks' && this.dataWrapper[everyMandatoryField]) {
        //             if (this.isCheckEmpty(this.dataWrapper.freightForwarderName) || this.isCheckEmpty(this.dataWrapper.freightForwarderAddress) || this.isCheckEmpty(this.dataWrapper.freightForwarderContactName) || this.isCheckEmpty(this.dataWrapper.freightForwarderContactEmail) || this.isCheckEmpty(this.dataWrapper.freightForwarderContactNumber)) {
        //                 checkMandatory = false;
        //             }
        //         } else if (everyMandatoryField === 'showHidePoTermsForCip' && this.dataWrapper[everyMandatoryField]) {
        //             if (this.isCheckEmpty(this.dataWrapper.portOfDestinationValue) || this.isCheckEmpty(this.dataWrapper.insuranceTermsValue)) {
        //                 checkMandatory = false;
        //             }
        //         } else if (everyMandatoryField === 'showHideOtherPaymentTerms' && this.dataWrapper[everyMandatoryField]) {
        //             if (this.isCheckEmpty(this.dataWrapper.otherPaymentTermsValue)) {
        //                 checkMandatory = false;
        //             }
        //         } else if (everyMandatoryField === 'showHidePoTermsForInr' && this.dataWrapper[everyMandatoryField]) {
        //             if (this.isCheckEmpty(this.dataWrapper.modeOfShipment)) {
        //                 checkMandatory = false;
        //                 // var checkValue = inputMandatoryFields.findIndex(item => (item === 'PO TERMS'));
        //                 // if (checkValue < 0) {
        //                 //     inputMandatoryFields.push('PO TERMS');
        //                 // }
        //             }
        //         } else if (this.isCheckEmpty(this.dataWrapper[everyMandatoryField])) {
        //             console.log(everyMandatoryField);
        //             checkMandatory = false;
        //         }
        //     }
        // })
        if (checkMandatory) {
            let checkValidationOnPoDate = true;
            let checkValidationOnBgCollectionTarget = true;
            this.saveValidationFields.forEach(everyField => {
                if (checkValidationOnPoDate && checkValidationOnBgCollectionTarget) {
                    try {
                        let currentDate = new Date();
                        if (everyField === 'poDate' && !(this.isCheckEmpty(this.dataWrapper.poDate))) {
                            let selectedDate = new Date(this.dataWrapper.poDate);
                            if (selectedDate > currentDate) {
                                checkValidationOnPoDate = false;
                            }
                        } else if (everyField === 'bgcollectiontarget' && !(this.isCheckEmpty(this.dataWrapper.bgcollectiontarget))) {
                            selectedDate = new Date(this.dataWrapper.bgcollectiontarget);
                            if (selectedDate > currentDate) {
                                checkValidationOnBgCollectionTarget = false;
                            }
                        }
                    } catch (error) {
                        console.log(error.message)
                    }
                }
            })
            if (checkValidationOnPoDate && checkValidationOnBgCollectionTarget) {
                console.log('JSON.stringify(this.dataWrapper)-->',JSON.stringify(this.dataWrapper));
                saveData({ jsonData: JSON.stringify(this.dataWrapper), recordId: this.recordId })
                    .then((response) => {
                        if (response.isSuccess) {
                            this.showToast('Record Updated Successfully.', 'success');
                            this.dispatchEvent(new RefreshEvent());
                            refreshApex(this.wiredResponse);
                        } else {
                            this.showToast(response.body, 'error');
                        }
                    })
                    .catch((error) => {
                        this.showToast(error.message, 'error');
                    })
            } else {
                if (!checkValidationOnPoDate) {
                    this.showToast('PO Date cannot be greater than todays date', 'warning');
                }
                if (!checkValidationOnBgCollectionTarget) {
                    this.showToast('BG Collection Target cannot be greater than todays date', 'warning');
                }
            }
        } else {
            this.showToast('Please input mandatory fields', 'warning');
        }
    }
    handleOverAllExpensesChange() {
        try {
            let sumOfExpenses = 0;
            if (!(this.isCheckEmpty(this.dataWrapper.subTotal1Value))) {
                sumOfExpenses = sumOfExpenses + parseFloat(this.dataWrapper.subTotal1Value, 10);
            }
            if (!(this.isCheckEmpty(this.dataWrapper.costOfIqAndOQValue))) {
                sumOfExpenses = sumOfExpenses + parseFloat(this.dataWrapper.costOfIqAndOQValue, 10);
            }
            if (!(this.isCheckEmpty(this.dataWrapper.commissionAmountValue)) && this.dataWrapper.commissionPayableValue !== 'No') {
                sumOfExpenses = sumOfExpenses + parseFloat(this.dataWrapper.commissionAmountValue, 10);
            }
            if (!(this.isCheckEmpty(this.dataWrapper.installationCostValue))) {
                sumOfExpenses = sumOfExpenses + parseFloat(this.dataWrapper.installationCostValue, 10);
            }
            if (!(this.isCheckEmpty(this.dataWrapper.warrantyCostValue)) && this.dataWrapper.additionalWarrantyValue !== 'No') {
                sumOfExpenses = sumOfExpenses + parseFloat(this.dataWrapper.warrantyCostValue, 10);
            }
            if (!(this.isCheckEmpty(this.dataWrapper.amcCostValue)) && this.dataWrapper.amcOfferedValue !== 'No') {
                sumOfExpenses = sumOfExpenses + parseFloat(this.dataWrapper.amcCostValue, 10);
            }
            if (!(this.isCheckEmpty(this.dataWrapper.pbgPeriodCostValue)) && this.dataWrapper.pbgAsPerPoValue !== 'No') {
                sumOfExpenses = sumOfExpenses + parseFloat(this.dataWrapper.pbgPeriodCostValue, 10);
            }
            if (!(this.isCheckEmpty(this.dataWrapper.transportChargesValue))) {
                if (this.dataWrapper.isTransportChange == false) {
                    sumOfExpenses = sumOfExpenses + parseFloat(this.dataWrapper.transportChargeValueFromBackend, 10);
                } else {
                    sumOfExpenses = sumOfExpenses + parseFloat(this.dataWrapper.transportChargesValue, 10);
                }
            }
            if (!(this.isCheckEmpty(sumOfExpenses))) {
                this.dataWrapper.overAllExpenseAgainstOrderValue = sumOfExpenses;
            }
        } catch (error) {
            console.log('handleOverAllExpensesChange error-------------------->' + error.message);
        }
    }
    handlePbgCostChange(field) {
        if (!(this.isCheckEmpty(this.dataWrapper.pbgValue) && this.isCheckEmpty(this.dataWrapper.pbgPeriodValue))) {
            this.dataWrapper.pbgPeriodCostValue = (parseFloat(this.dataWrapper.pbgValue, 10) * parseFloat(this.dataWrapper.pbgPeriodValue, 10) * 36) / 1000;
        } else {
            this.dataWrapper.pbgPeriodCostValue = '';
        }
    }
    handlePbgAsPerPoChange(field) {
        switch (this.dataWrapper[field]) {
            case 'Yes':
                this.dataWrapper.showHidePbgPoFields = true;
                break;
            default:
                this.dataWrapper.pbgValue = 0;
                this.dataWrapper.pbgPeriodValue = 0;
                this.dataWrapper.pbgPeriodCostValue = 0;
                this.dataWrapper.showHidePbgPoFields = false;
        }
    }
    handleAmcOfferedChange(field) {
        switch (this.dataWrapper[field]) {
            case 'Yes':
                this.dataWrapper.showHideAmcOfferedFields = true;
                break;
            default:
                this.dataWrapper.amcCostValue = 0;
                this.dataWrapper.amcDurationValue = '';
                this.dataWrapper.showHideAmcOfferedFields = false;
        }
    }
    handleAdditionalWarrantyChange(field) {
        switch (this.dataWrapper[field]) {
            case 'Yes':
                this.dataWrapper.showHideAdditionalWarrantyFields = true;
                break;
            default:
                this.dataWrapper.warrantyCostValue = 0;
                this.dataWrapper.warrantyDurationValue = '';
                this.dataWrapper.showHideAdditionalWarrantyFields = false;
        }
    }
    handleCommissionPayableChange(field) {
        switch (this.dataWrapper[field]) {
            case 'Yes':
                this.dataWrapper.showHideCommissionPayableFields = true;
                break;
            default:
                this.dataWrapper.showHideCommissionPayableFields = false;
                this.dataWrapper.commissionAmountValue = 0;
            // this.dataWrapper.bankNameValue = '';
            // this.dataWrapper.bankAccountNoValue = '';
            // this.dataWrapper.bankIfscCodeValue = '';
            // this.dataWrapper.bankBranchNameValue = '';
            // this.dataWrapper.bankAccountHolderNameValue = '';
            // this.dataWrapper.bankPanNoValue = '';
            // this.dataWrapper.bankCopyOfPanValue = '';
        }
    }
    handleIqOqScopeValueChange(field) {
        switch (this.dataWrapper[field]) {
            case 'Yes':
                this.dataWrapper.showHideIsIqOqInOurScopeFields = true;
                break;
            default:
                this.dataWrapper.showHideIsIqOqInOurScopeFields = false;
                this.dataWrapper.costOfIqAndOQValue = 0;
        }
    }
    handlePaymentTermsChange(field) {
        switch (this.dataWrapper[field]) {
            case 'CAD':
                this.dataWrapper.showHideOtherPaymentTerms = false;
                this.dataWrapper.showHidepaymentTermFields = true;
                this.dataWrapper.showCadTerms = true;
                this.dataWrapper.otherPaymentTermsValue = '';
                break;
            case 'Others':
                this.dataWrapper.showHideOtherPaymentTerms = true;
                this.dataWrapper.showHidepaymentTermFields = false;
                 this.dataWrapper.showCadTerms = false;
                break;
            default:
                this.dataWrapper.showHideOtherPaymentTerms = false;
                this.dataWrapper.showHidepaymentTermFields = false;
                this.dataWrapper.otherPaymentTermsValue = '';
            // this.dataWrapper.bankNameValue = '';
            // this.dataWrapper.bankIfscCodeValue = '';
            // this.dataWrapper.bankBranchNameValue = '';
            // this.dataWrapper.bankSwiftCodeValue = '';
            // this.dataWrapper.bankAccountNoValue = '';
            // this.dataWrapper.bankAddressValue = '';
            // this.dataWrapper.bankEmailIdValue = '';
        }
    }
    handlFfreeOfCostIncludedChange(field) {
        switch (this.dataWrapper[field]) {
            case 'Yes':
                this.dataWrapper.showFreeCostTable = true;
                break;
            case 'No':
               this.dataWrapper.showFreeCostTable = false;
                break;
            default:
                this.dataWrapper.showFreeCostTable = false;
            
        }
    }
    handlePoTermsChange(field) {
        switch (this.dataWrapper[field]) {
            case 'Ex. Works':
                this.dataWrapper.showHidePoTermsForInr = false;
                this.dataWrapper.showHidePoTermsForCip = false;
                this.dataWrapper.showHidePoTermsForFob = false;
                this.dataWrapper.showHidePoTermsForCif = false;
                this.dataWrapper.showHidePoTermsForExWorks = true;
                this.dataWrapper.showHidePoTermsForFobOrExWorks = true;
                this.dataWrapper.portOfDestinationValue = '';
                this.dataWrapper.insuranceTermsValue = '';
                this.dataWrapper.cifChargesValue = 0;
                this.dataWrapper.fobChargesValue = 0;
                break;
            case 'FOB':
                this.dataWrapper.showHidePoTermsForInr = false;
                this.dataWrapper.showHidePoTermsForCip = false;
                this.dataWrapper.showHidePoTermsForFob = true;
                this.dataWrapper.showHidePoTermsForCif = false;
                this.dataWrapper.showHidePoTermsForExWorks = false;
                this.dataWrapper.showHidePoTermsForFobOrExWorks = true;
                this.dataWrapper.portOfDestinationValue = '';
                this.dataWrapper.insuranceTermsValue = '';
                this.dataWrapper.cifChargesValue = 0;
                break;
            case 'CIP':
                this.dataWrapper.showHidePoTermsForInr = false;
                this.dataWrapper.showHidePoTermsForCip = true;
                this.dataWrapper.showHidePoTermsForFob = false;
                this.dataWrapper.showHidePoTermsForCif = false;
                this.dataWrapper.showHidePoTermsForExWorks = false;
                this.dataWrapper.showHidePoTermsForFobOrExWorks = false;
                this.dataWrapper.freightForwarderName = '';
                this.dataWrapper.freightForwarderContactNumber = '';
                this.dataWrapper.freightForwarderContactName = '';
                this.dataWrapper.freightForwarderContactEmail = '';
                this.dataWrapper.freightForwarderAddress = '';
                break;
            case 'CIF':
                this.dataWrapper.showHidePoTermsForInr = false;
                this.dataWrapper.showHidePoTermsForCip = false;
                this.dataWrapper.showHidePoTermsForFob = false;
                this.dataWrapper.showHidePoTermsForCif = true;
                this.dataWrapper.showHidePoTermsForExWorks = false;
                this.dataWrapper.showHidePoTermsForFobOrExWorks = false;
                this.dataWrapper.freightForwarderName = '';
                this.dataWrapper.freightForwarderContactNumber = '';
                this.dataWrapper.freightForwarderContactName = '';
                this.dataWrapper.freightForwarderContactEmail = '';
                this.dataWrapper.freightForwarderAddress = '';
                this.dataWrapper.portOfDestinationValue = '';
                this.dataWrapper.insuranceTermsValue = '';
                break;
            case 'INR':
                this.dataWrapper.showHidePoTermsForInr = true;
                this.dataWrapper.showHidePoTermsForCip = false;
                this.dataWrapper.showHidePoTermsForFob = false;
                this.dataWrapper.showHidePoTermsForCif = false;
                this.dataWrapper.showHidePoTermsForExWorks = false;
                this.dataWrapper.showHidePoTermsForFobOrExWorks = false;
                this.dataWrapper.portOfDestinationValue = '';
                this.dataWrapper.insuranceTermsValue = '';
                this.dataWrapper.freightForwarderName = '';
                this.dataWrapper.freightForwarderContactNumber = '';
                this.dataWrapper.freightForwarderContactName = '';
                this.dataWrapper.freightForwarderContactEmail = '';
                this.dataWrapper.freightForwarderAddress = '';
                this.dataWrapper.modeOfShipment = '';
                this.dataWrapper.cifChargesValue = 0;
                this.dataWrapper.fobChargesValue = 0;
                break;
            default:
                this.dataWrapper.showHidePoTermsForInr = false;
                this.dataWrapper.showHidePoTermsForCip = false;
                this.dataWrapper.showHidePoTermsForFob = false;
                this.dataWrapper.showHidePoTermsForCif = false;
                this.dataWrapper.showHidePoTermsForExWorks = false;
                this.dataWrapper.showHidePoTermsForFobOrExWorks = false;
                this.dataWrapper.portOfDestinationValue = '';
                this.dataWrapper.insuranceTermsValue = '';
                this.dataWrapper.freightForwarderName = '';
                this.dataWrapper.freightForwarderContactNumber = '';
                this.dataWrapper.freightForwarderContactName = '';
                this.dataWrapper.freightForwarderContactEmail = '';
                this.dataWrapper.freightForwarderAddress = '';
        }

    }
    handleSubTotalChange() {
        try {
            if (!(this.isCheckEmpty(this.dataWrapper.subTotalValue))) {
                let calculateInstallationCost = ((parseFloat(this.dataWrapper.subTotalValue, 10) * 0.5) / 100);
                let calculateAdditionalWarrantyCost = ((parseFloat(this.dataWrapper.subTotalValue, 10) * 25) / 1000);
                let calculateAmcOfferedCost = ((parseFloat(this.dataWrapper.subTotalValue, 10) * 25) / 1000);
                // this.dataWrapper.installationCostValue = (calculateInstallationCost >= 10000) ? calculateInstallationCost : 10000;
                // this.dataWrapper.calculateAdditionalWarrantyCost = (calculateAdditionalWarrantyCost >= 25000) ? calculateAdditionalWarrantyCost : 25000;
                // this.dataWrapper.calculateAmcOfferedCost = (calculateAmcOfferedCost >= 20000) ? calculateAmcOfferedCost : 20000;
                if (calculateInstallationCost >= 3000) {
                    this.dataWrapper.installationCostValue = calculateInstallationCost;
                } else {
                    this.dataWrapper.installationCostValue = 3000;
                }
                if (!(this.isCheckEmpty(this.dataWrapper.warrantyDurationValue)) && (parseInt(this.dataWrapper.warrantyDurationValue, 10) > 0) && this.dataWrapper.additionalWarrantyValue !== 'No') {
                    if (calculateAdditionalWarrantyCost >= 25000) {
                        this.dataWrapper.warrantyCostValue = calculateAdditionalWarrantyCost;
                    } else {
                        this.dataWrapper.warrantyCostValue = 25000;
                    }
                    this.dataWrapper.warrantyCostValue = this.dataWrapper.warrantyCostValue * parseInt(this.dataWrapper.warrantyDurationValue, 10);
                } else {
                    this.dataWrapper.warrantyCostValue = 0;
                }
                if (!(this.isCheckEmpty(this.dataWrapper.amcDurationValue)) && (parseInt(this.dataWrapper.amcDurationValue, 10) > 0) && this.dataWrapper.amcOfferedValue !== 'No') {
                    if (calculateAmcOfferedCost >= 20000) {
                        this.dataWrapper.amcCostValue = calculateAmcOfferedCost;
                    } else {
                        this.dataWrapper.amcCostValue = 20000;
                    }
                    this.dataWrapper.amcCostValue = this.dataWrapper.amcCostValue * (parseInt(this.dataWrapper.amcDurationValue, 10));
                } else {
                    this.dataWrapper.amcCostValue = 0;
                }
            }
        } catch (error) {
            console.log('error message handleSubTotalChange' + error.message);
        }
    }
    handleGrandTotalChange() {
        if (!(this.isCheckEmpty(this.dataWrapper.subTotalValue))) {
            if (!(this.isCheckEmpty(this.dataWrapper.gstInrDutyValue)) && (this.dataWrapper.typeOfOrder === 'INR' || this.dataWrapper.typeOfOrder === 'CBW-INR')) {
                this.dataWrapper.grandTotalValue = parseFloat(this.dataWrapper.subTotalValue, 10) + parseFloat(this.dataWrapper.gstInrDutyValue, 10);
            } else {
                this.dataWrapper.grandTotalValue = parseFloat(this.dataWrapper.subTotalValue, 10);
            }
        } else {
            this.dataWrapper.grandTotalValue = 0;
        }
    }
    handleTypeOfOrderChange(field) {
        this.dataWrapper.showpoTermsOptionsForFC = false;
        switch (this.dataWrapper[field]) {
            case 'FC':
                this.dataWrapper.showHideFcFields = true;
                this.dataWrapper.showHideCbwFields = false;
                this.dataWrapper.showHideInrFields = false;
                this.dataWrapper.customDutyValue = 0;
                this.dataWrapper.clearanceChargesValue = 0;
                this.dataWrapper.transportChargesValue = 0;
                this.dataWrapper.showpoTermsOptionsForFC = true;
                break;
            case 'CBW-INR':
                this.dataWrapper.showHideFcFields = false;
                this.dataWrapper.showHideCbwFields = true;
                this.dataWrapper.showHideInrFields = false;
                this.dataWrapper.fobChargesValue = 0;
                this.dataWrapper.cifChargesValue = 0;
                break;
            case 'INR':
                this.dataWrapper.showHideFcFields = false;
                this.dataWrapper.showHideCbwFields = false;
                this.dataWrapper.showHideInrFields = true;
                this.dataWrapper.fobChargesValue = 0;
                this.dataWrapper.cifChargesValue = 0;
                this.dataWrapper.customDutyValue = 0;
                this.dataWrapper.clearanceChargesValue = 0;
                this.dataWrapper.portOfDestinationValue = '';
                this.dataWrapper.insuranceTermsValue = '';
                break;
            case 'SEZ':
                this.dataWrapper.showHideFcFields = true;
                this.dataWrapper.showHideCbwFields = false;
                this.dataWrapper.showHideInrFields = false;
                this.dataWrapper.customDutyValue = 0;
                this.dataWrapper.clearanceChargesValue = 0;
                this.dataWrapper.transportChargesValue = 0;
                break;
            default:
                this.dataWrapper.showHideFcFields = false;
                this.dataWrapper.showHideCbwFields = false;
                this.dataWrapper.showHideInrFields = false;
                this.dataWrapper.fobChargesValue = 0;
                this.dataWrapper.cifChargesValue = 0;
                this.dataWrapper.customDutyValue = 0;
                this.dataWrapper.clearanceChargesValue = 0;
                this.dataWrapper.transportChargesValue = 0;
        }
    }
    handleUpperCaseChange(field) {
        if (!(this.isCheckEmpty(this.dataWrapper[field]))) {
            this.dataWrapper[field] = (this.dataWrapper[field]).toUpperCase();
        }
    }
    handleSpaceRemoveChange(field) {
        if (!(this.isCheckEmpty(this.dataWrapper[field]))) {
            this.dataWrapper[field] = (this.dataWrapper[field]).split(' ').join('');
        }
    }
    handleBranchChange(field) {
        let value = this.dataWrapper[field];
        if (value === 'Hyderabad' || value === 'Bengaluru' || value === 'Chennai' || value === 'Thiruvananthapuram' || value === 'Visakhapatnam') {
            this.dataWrapper.region = 'South';
        } else if (value === 'Delhi-1' || value === 'Delhi-2' || value === 'Chandigarh') {
            this.dataWrapper.region = 'North';
        } else if (value === 'Mumbai' || value === 'Pune' || value === 'Ahmedabad' || value === 'Vadodara') {
            this.dataWrapper.region = 'West';
        } else if (value === 'Kolkata') {
            this.dataWrapper.region = 'East';
        } else {
            this.dataWrapper.region = '';
        }
    }
    handleTypeOfCustomerChange(field) {
        const govTypes = ['Government', 'Academia-Government', 'Government and Regulatory Bodies'];
        if (govTypes.includes(this.dataWrapper[field])) {
            this.dataWrapper.showHideEmdDetailsSection = true;
        } else {
            this.dataWrapper.showHideEmdDetailsSection = false;
            this.dataWrapper.valueOfEmd = 0;
            this.dataWrapper.ddNumber = '';
            this.dataWrapper.dateOfDD = '';
            this.dataWrapper.emdCollectiondate = '';
        }
    }
    handleEmdSubmittedChange(field) {
        if (this.dataWrapper[field] === 'Yes') {
            this.dataWrapper.showEmdDetailsFields = true;
        } else {
            this.dataWrapper.showEmdDetailsFields = false;
            this.dataWrapper.valueOfEmd = 0;
            this.dataWrapper.ddNumber = '';
            this.dataWrapper.dateOfDD = '';
            this.dataWrapper.emdCollectiondate = '';
        }
    }
    handleBgSubmittedChange(field) {
        if (this.dataWrapper[field] === 'Yes') {
            this.dataWrapper.showBgDetailsFields = true;
        } else {
            this.dataWrapper.showBgDetailsFields = false;
            this.dataWrapper.valueOfBg = '';
            this.dataWrapper.bgcollectiontarget = '';
        }
    }
    showToast(message, variant) {
        const event = new ShowToastEvent({
            title: variant,
            message: message,
            mode: 'dismissable',
            variant: variant
        });
        this.dispatchEvent(event);
    }
    getValue(object, path) {
        const parts = path.split(",");
        return parts.reduce((value, key) => value ? value[key] : value, object);
    }
    isCheckEmpty(object) {
        return (object === undefined || object === '' || object.length === 0 || object === null || object == null)
    }
}