import {LightningElement, api, wire} from 'lwc';
import USER_ID from '@salesforce/user/Id';
import { createRecord} from 'lightning/uiRecordApi';
import { getRecord} from 'lightning/uiRecordApi';
import {getObjectInfo} from 'lightning/uiObjectInfoApi';
import {ShowToastEvent} from 'lightning/platformShowToastEvent';
import {gql, graphql} from 'lightning/uiGraphQLApi';

import WORK_ORDER_OBJECT from '@salesforce/schema/WorkOrder';
import LOCATION from '@salesforce/schema/WorkOrder.LocationId';
import WORK_ORDER_TYPE from '@salesforce/schema/WorkOrder.SFS_Work_Order_Type__c';
import ACCOUNT_ID from '@salesforce/schema/WorkOrder.AccountId';
import SUBJECT from '@salesforce/schema/WorkOrder.Subject';
import WORK_TYPE from '@salesforce/schema/WorkOrder.WorkTypeId';
import START_DATE from '@salesforce/schema/WorkOrder.StartDate';
import DESCRIPTION from '@salesforce/schema/WorkOrder.Description';
import STATUS from '@salesforce/schema/WorkOrder.Status';
import PRIORITY from '@salesforce/schema/WorkOrder.Priority';
import SAP_ORDER_TYPE from '@salesforce/schema/WorkOrder.SFS_SAP_Order_Type__c';
import PRODUCT_MATERIAL from '@salesforce/schema/WorkOrder.SFS_SAP_ServiceProductMaterial__c';
import PRICEBOOK from '@salesforce/schema/WorkOrder.Pricebook2Id';
import COMMENT from '@salesforce/schema/WorkOrder.SFS_Comment__c';
import LABOR_HOURS from '@salesforce/schema/WorkOrder.SFS_Labor_Hours__c';
import TRAVEL_HOURS from '@salesforce/schema/WorkOrder.SFS_Travel_Hours__c';
import END_DATE from '@salesforce/schema/WorkOrder.EndDate';
import RESOLUTION_DATE from '@salesforce/schema/WorkOrder.SFS_Actual_Resolution_Date__c';
import RECORDTYPE_ID from '@salesforce/schema/WorkOrder.RecordTypeId';
import SAP_PLANT from '@salesforce/schema/WorkOrder.SFS_SAP_Plant__c';
import ERP_SOURCE from '@salesforce/schema/WorkOrder.SFS_ERP_Source__c';
import DURATION from '@salesforce/schema/WorkOrder.Duration';
import FROM_ACTION_LAUNCHER from '@salesforce/schema/WorkOrder.From_Action_Launcher__c';
import CLOSED_BY from '@salesforce/schema/WorkOrder.SFS_Closed_By__c';
import CLOSED_ON from '@salesforce/schema/WorkOrder.SFS_Closed_On__c';

import {
    NavigationMixin
} from 'lightning/navigation';

const LOCATION_FIELDS = ['Location.Id', 'Location.Name', 'Location.AccountId','Location.SFS_Plant__c'];

const CONFIG_QUERY = gql`query getConfig {
    uiapi {
        query {
            Work_Order_Offline_Config__c(where: { Order_Type__c: { eq: "Courtesy" } } first: 1) {
                edges {
                    node { Work_Type__c { value }
                    PriceBook_Name__c { value } 
                    }}}}
                }
            }`;

const DEFAULTS_QUERY = gql`
query getDefaults($workTypeName: String!, $priceBookName: String!) {
    uiapi {
        query {
            WorkType(
                where: { Name: { eq: $workTypeName } }
                first: 1
            ) {
                edges {
                    node {
                        Id
                    }
                }
            }

            Pricebook2(
                where: {
                    Name: { eq: $priceBookName }
                    IsStandard: { eq: true }
                    IsActive: { eq: true }
                }
                first: 1
            ) {
                edges {
                    node {
                        Id
                    }
                }
            }
        }
    }
}`;
export default class NewCourtesyWorkOrder extends NavigationMixin(LightningElement) {

    @api recordId;

    laborHours;
    travelHours;
    actualResolutionDate = new Date().toISOString();
    comments;
    locationId;
    locationPlant
    locationName;
    locationAccountId;
    workTypeName;
    priceBookName;
    defaultWorkType;
    defaultPricebook;
    woRecord;
    errorMessages=[];
    isLoading=false;

    userId = USER_ID;

    @wire(graphql, { query: CONFIG_QUERY}) wiredConfig({data, errors}) {
        console.log('CONFIG DATA', JSON.stringify(data));
        console.log('CONFIG ERRORS', JSON.stringify(errors));

        if (data) {
            const config = data.uiapi.query.Work_Order_Offline_Config__c.edges?.[0]?.node;

            this.workTypeName = config?.Work_Type__c?.value;
            this.priceBookName = config?.PriceBook_Name__c?.value;

            console.log('workTypeName', this.workTypeName);
            console.log('priceBookName', this.priceBookName);

        }
    }

    @wire(graphql, {query: DEFAULTS_QUERY, variables: '$defaultsVariables'}) wiredDefaults({ data, errors}) {
        if (data) {
            this.defaultWorkType = data.uiapi.query.WorkType.edges?.[0]?.node?.Id;
            this.defaultPricebook = data.uiapi.query.Pricebook2.edges?.[0]?.node?.Id;
        }
        if (errors) {
            console.error(errors);
        }
    }


    @wire(getRecord, {  recordId: '$recordId', fields: LOCATION_FIELDS }) locationRecord({ data, error}) {
        if (data) {
            this.locationId = data.fields.Id.value;
            this.locationName = data.fields.Name.value;
            this.locationAccountId = data.fields.AccountId.value;
            this.locationPlant=data.fields.SFS_Plant__c.value;
        }
    }

    @wire(getObjectInfo, { objectApiName: WORK_ORDER_OBJECT }) objectInfo;

    get recordTypeId() {
        if (!this.objectInfo?.data) {
            return null;
        }

        const rtInfos = this.objectInfo.data.recordTypeInfos;
        return Object.keys(rtInfos).find(rtId => rtInfos[rtId].name === 'Customer Relationship');
    }

    get defaultsVariables() {
        if (!this.workTypeName || !this.priceBookName) {
            return undefined;
        }
        return {
            workTypeName: this.workTypeName,
            priceBookName: this.priceBookName
        };
    }

    handleLaborHours(event) {
        this.laborHours = Number(event.target.value || 0);
    }

    handleTravelHours(event) {
        this.travelHours = Number(event.target.value || 0);
    }

    handleDecimalKeyDown(event) {
        const value = event.target.value || '';

        if (event.key === ',') {
            event.preventDefault();
            return;
        }

        const allowedKeys = [
            'Backspace',
            'Delete',
            'ArrowLeft',
            'ArrowRight',
            'Tab'
        ];

        if (allowedKeys.includes(event.key)) {
            return;
        }

        if (event.key === '.' && value.includes('.')) {
            event.preventDefault();
            return;
        }

        if (value.includes('.')) {
            const decimalPart = value.split('.')[1] || '';
            if (decimalPart.length >= 1 && /\d/.test(event.key)) {
                event.preventDefault();
            }
        }
    }

    handleResolutionDate(event) {
        this.actualResolutionDate = event.target.value;
    }

    handleReason(event) {
        this.reason = event.detail.value;
    }

    handleComments(event) {
        this.comments = event.target.value;
    }

    //Check for UI validations
    validate() {
        const errors = [];

        if (!this.laborHours) {
            errors.push('Labor Hours is required');
        } else if (this.laborHours > 16) {
            errors.push('Each LABOR line cannot exceed 16 hours. Please enter an updated value.');
        }

        if (!this.travelHours) {
            errors.push('Travel Hours is required');
        } else if (this.travelHours > 8) {
            errors.push('Each TRAVEL line cannot exceed 8 hours. Please enter an updated value.');
        }

        if (errors.length > 0) {
            this.errorMessages=errors;
            return false;
        }
        return true;

    }

    async createWorkOrder() {
        const totalHours = this.laborHours + this.travelHours;
        const resolutionDate = new Date(this.actualResolutionDate);
        const startDate = new Date(resolutionDate.getTime() - (totalHours * 60 * 60 * 1000));

        const fields = {};

        fields[RECORDTYPE_ID.fieldApiName] = this.recordTypeId;
        fields[WORK_ORDER_TYPE.fieldApiName] = 'Courtesy';
        fields[ACCOUNT_ID.fieldApiName] = this.locationAccountId;
        fields[WORK_TYPE.fieldApiName] = this.defaultWorkType;
        fields[PRICEBOOK.fieldApiName] = this.defaultPricebook;
        fields[STATUS.fieldApiName] = 'Open';
        fields[START_DATE.fieldApiName] = startDate.toISOString();
        fields[END_DATE.fieldApiName] = this.actualResolutionDate;
        fields[RESOLUTION_DATE.fieldApiName] = this.actualResolutionDate;
        fields[SUBJECT.fieldApiName] = 'Courtesy Work Order';
        fields[LOCATION.fieldApiName] = this.locationId;
        fields[PRIORITY.fieldApiName] = 'Low';
        fields[SAP_ORDER_TYPE.fieldApiName] = 'ZM14';
        fields[PRODUCT_MATERIAL.fieldApiName] = 'SM COURTESY CALL';
        fields[DESCRIPTION.fieldApiName] = 'Courtesy visit to site...no specific issues addressed';
        fields[LABOR_HOURS.fieldApiName] = this.laborHours;
        fields[TRAVEL_HOURS.fieldApiName] = this.travelHours;
        fields[COMMENT.fieldApiName] = this.comments;
        fields[DURATION.fieldApiName] = this.laborHours+this.travelHours;
        fields[SAP_PLANT.fieldApiName]=this.locationPlant;
        fields[ERP_SOURCE.fieldApiName]='SAP';
        fields[FROM_ACTION_LAUNCHER.fieldApiName] = true;
        fields[CLOSED_BY.fieldApiName] = USER_ID;
        fields[CLOSED_ON.fieldApiName] = new Date().toISOString();

        try {
        const record = await createRecord({ apiName: 'WorkOrder', fields });
        return record.id;
        } catch (error) {
        let uiMessage = error?.body?.message || 'An error occurred while creating Work Order';

        if (error?.body?.output?.fieldErrors) {
            const fieldErrs = error.body.output.fieldErrors;
            const messages = [];
            for (const field in fieldErrs) {
                fieldErrs[field].forEach(e => {
                    messages.push(`${e.fieldLabel || field}: ${e.message}`);
                });
            }
            if (messages.length) uiMessage = messages.join(' | ');
        }

        if (error?.body?.output?.errors?.length) {
            uiMessage = error.body.output.errors.map(e => e.message).join(', ');
        }

        throw new Error(uiMessage); 
        }
    }

    get hasErrors() {
        return this.errorMessages && this.errorMessages.length > 0;
    }

    clearErrors() {
        this.errorMessages = [];
    }

    //Handles the validation and creation of Work Order record
    async handleSubmit() {
        try {
            const isValid = this.validate();
            if (!isValid) {
                return;
            }

            this.errorMessages = [];
            this.isLoading=true;
            const wo = await this.createWorkOrder();
            console.log('Record Created', wo);

            this.dispatchEvent(
                new ShowToastEvent({
                    title: 'Success',
                    message: 'Courtesy Work Order Created',
                    variant: 'success'
                }));
            this.navigateToWorkOrder(wo);
        } catch (error) {
            this.dispatchEvent(
                new ShowToastEvent({
                    title: 'Error',
                    message: error?.body?.message || error?.message || 'Unknown Error',
                    variant: 'error'
                })
            );
        }
        finally{
            this.isLoading = false;
        }
    }

    //Navigation for desktop and FSL mobile
    navigateToWorkOrder(workOrderId) {
        if (this.isFieldServiceMobileApp()) {
            this[NavigationMixin.Navigate]({
                type: 'standard__webPage',
                attributes: {
                    url: 'com.salesforce.fieldservice://v1/sObject/' + workOrderId + '/details'
                }
            });
            return;
        }

        this[NavigationMixin.Navigate]({
            type: 'standard__recordPage',
            attributes: {
                recordId: workOrderId,
                objectApiName: 'WorkOrder',
                actionName: 'view'
            }
        });
    }

    /** Detects whether the component is running inside the Field Service mobile app */
    isFieldServiceMobileApp() {
        const userAgent = (navigator && navigator.userAgent ? navigator.userAgent : '').toLowerCase();
        const href = (window && window.location && window.location.href ? window.location.href : '').toLowerCase();
        const hasFslUaMarker =
            userAgent.includes('fieldservice') || userAgent.includes('salesforce field service');
        const inSalesforceContainer = !!(window && window.sforce && window.sforce.one);
        const hasFslScheme = href.startsWith('com.salesforce.fieldservice://');

        return hasFslUaMarker || (inSalesforceContainer && hasFslUaMarker) || hasFslScheme;
    }


}