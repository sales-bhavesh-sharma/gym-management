import { LightningElement, wire } from 'lwc';
import { NavigationMixin } from 'lightning/navigation';
import { refreshApex } from '@salesforce/apex';
import {
    MessageContext,
    publish,
    subscribe,
    unsubscribe,
    APPLICATION_SCOPE
} from 'lightning/messageService';
import GYM_PAYMENT_SYNC from '@salesforce/messageChannel/GymPaymentSync__c';
import getPendingDues from '@salesforce/apex/GymDuePaymentController.getPendingDues';
import GymCollectPaymentModal from 'c/gymCollectPaymentModal';

export default class GymDuePaymentsList extends NavigationMixin(LightningElement) {
    dues = [];
    searchTerm = '';
    wiredDuesResult;
    subscription = null;

    @wire(MessageContext)
    messageContext;

    @wire(getPendingDues)
    wiredDues(result) {
        this.wiredDuesResult = result;
        if (result.data) {
            this.dues = result.data.map((item) => ({
                ...item,
                formattedDue: this.formatInr(item.totalPendingDue)
            }));
        } else if (result.error) {
            this.dues = [];
        }
    }

    connectedCallback() {
        this.subscribeToSync();
    }

    disconnectedCallback() {
        if (this.subscription) {
            unsubscribe(this.subscription);
            this.subscription = null;
        }
    }

    subscribeToSync() {
        if (this.subscription || !this.messageContext) {
            return;
        }
        this.subscription = subscribe(
            this.messageContext,
            GYM_PAYMENT_SYNC,
            (message) => {
                if (message && message.actionType === 'PAYMENT_COLLECTED' && this.wiredDuesResult) {
                    refreshApex(this.wiredDuesResult);
                }
            },
            { scope: APPLICATION_SCOPE }
        );
    }

    get cardTitle() {
        return `Pending Dues (${this.dues.length})`;
    }

    get totalPendingAmount() {
        return this.dues.reduce((sum, m) => sum + Number(m.totalPendingDue || 0), 0);
    }

    get formattedTotalDue() {
        return this.formatInr(this.totalPendingAmount);
    }

    get totalDueBadgeClass() {
        return this.totalPendingAmount > 0
            ? 'slds-badge slds-theme_error due-total-badge'
            : 'slds-badge slds-theme_success due-total-badge';
    }

    get hasAnyDues() {
        return this.dues.length > 0;
    }

    get filteredDues() {
        const term = (this.searchTerm || '').trim().toLowerCase();
        if (!term) {
            return this.dues;
        }
        return this.dues.filter((m) => {
            const nameMatch = (m.memberName || '').toLowerCase().includes(term);
            const phoneMatch = (m.phone || '').toLowerCase().includes(term);
            return nameMatch || phoneMatch;
        });
    }

    get hasFilteredDues() {
        return this.filteredDues.length > 0;
    }

    handleSearchChange(event) {
        this.searchTerm = event.detail.value;
    }

    handleNavigateMember(event) {
        const recordId = event.currentTarget.dataset.id;
        this[NavigationMixin.Navigate]({
            type: 'standard__recordPage',
            attributes: {
                recordId,
                objectApiName: 'Contact',
                actionName: 'view'
            }
        });
    }

    async handleCollectClick(event) {
        const contactId = event.currentTarget.dataset.id;
        const member = this.dues.find((m) => m.contactId === contactId);
        if (!member) {
            return;
        }

        const result = await GymCollectPaymentModal.open({
            size: 'small',
            description: `Collect due payment from ${member.memberName}`,
            contactId: member.contactId,
            memberName: member.memberName,
            unpaidMemberships: member.unpaidMemberships
        });

        if (result && result.saved) {
            if (this.wiredDuesResult) {
                await refreshApex(this.wiredDuesResult);
            }
            publish(this.messageContext, GYM_PAYMENT_SYNC, {
                contactId: result.contactId,
                actionType: 'PAYMENT_COLLECTED'
            });
        }
    }

    formatInr(val) {
        return new Intl.NumberFormat('en-IN', {
            style: 'currency',
            currency: 'INR',
            maximumFractionDigits: 0
        }).format(Number(val || 0));
    }
}
