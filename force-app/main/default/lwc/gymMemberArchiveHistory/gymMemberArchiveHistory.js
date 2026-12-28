import { LightningElement, api, wire } from 'lwc';
import getArchivedHistory from '@salesforce/apex/GymArchiveHistoryController.getArchivedHistory';

const MEMBERSHIP_COLUMNS = [
    { label: 'Package', fieldName: 'packageName', type: 'text' },
    { label: 'Type', fieldName: 'membershipType', type: 'text' },
    { label: 'Status', fieldName: 'status', type: 'text' },
    { label: 'Start Date', fieldName: 'startDate', type: 'date' },
    { label: 'End Date', fieldName: 'endDate', type: 'date' },
    {
        label: 'Plan Amount',
        fieldName: 'planAmount',
        type: 'currency',
        typeAttributes: { currencyCode: 'INR' }
    }
];

const PAYMENT_COLUMNS = [
    { label: 'Payment Ref', fieldName: 'paymentRef', type: 'text' },
    { label: 'Date', fieldName: 'paymentDate', type: 'date' },
    {
        label: 'Amount',
        fieldName: 'amount',
        type: 'currency',
        typeAttributes: { currencyCode: 'INR' }
    },
    { label: 'Mode', fieldName: 'modeOfPayment', type: 'text' },
    { label: 'Notes', fieldName: 'notes', type: 'text' }
];

export default class GymMemberArchiveHistory extends LightningElement {
    @api recordId;

    hasArchive = false;
    lifetimePaid = 0;
    memberships = [];
    payments = [];

    membershipColumns = MEMBERSHIP_COLUMNS;
    paymentColumns = PAYMENT_COLUMNS;

    @wire(getArchivedHistory, { contactId: '$recordId' })
    wiredHistory({ data }) {
        if (data) {
            this.hasArchive = Boolean(data.hasArchive);
            this.lifetimePaid = data.lifetimePaid || 0;
            this.memberships = (data.memberships || []).map((m, idx) => ({
                ...m,
                key: `m-${idx}`
            }));
            this.payments = (data.payments || []).map((p, idx) => ({
                ...p,
                key: `p-${idx}`
            }));
        }
    }

    get hasMemberships() {
        return this.memberships.length > 0;
    }

    get hasPayments() {
        return this.payments.length > 0;
    }

    get formattedLifetimePaid() {
        return new Intl.NumberFormat('en-IN', {
            style: 'currency',
            currency: 'INR',
            maximumFractionDigits: 0
        }).format(Number(this.lifetimePaid || 0));
    }
}
