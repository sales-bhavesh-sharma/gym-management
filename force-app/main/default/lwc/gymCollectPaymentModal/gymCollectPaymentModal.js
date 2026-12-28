import { api } from 'lwc';
import LightningModal from 'lightning/modal';
import { ShowToastEvent } from 'lightning/platformShowToastEvent';
import getMemberUnpaidMemberships from '@salesforce/apex/GymDuePaymentController.getMemberUnpaidMemberships';
import collectDuePayment from '@salesforce/apex/GymDuePaymentController.collectDuePayment';

const PAYMENT_MODES = ['PhonePe', 'Paytm', 'Cash', 'UPI', 'Card', 'Bank Transfer'];
const MONTHS = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];

export default class GymCollectPaymentModal extends LightningModal {
    @api contactId;
    @api memberName;
    @api unpaidMemberships;

    plans = [];
    selectedMembershipId;
    amount = 0;
    paymentMode = 'PhonePe';
    paymentDate;
    notes = '';
    isBusy = false;

    connectedCallback() {
        const now = new Date();
        const yyyy = now.getFullYear();
        const mm = String(now.getMonth() + 1).padStart(2, '0');
        const dd = String(now.getDate()).padStart(2, '0');
        this.paymentDate = `${yyyy}-${mm}-${dd}`;

        if (this.unpaidMemberships && this.unpaidMemberships.length > 0) {
            this.initPlans(this.unpaidMemberships);
        } else if (this.contactId) {
            this.loadPlans();
        }
    }

    async loadPlans() {
        this.isBusy = true;
        try {
            const fetched = await getMemberUnpaidMemberships({ contactId: this.contactId });
            this.initPlans(fetched || []);
        } catch (error) {
            this.showToast('Error', this.extractError(error), 'error');
        } finally {
            this.isBusy = false;
        }
    }

    initPlans(planList) {
        this.plans = planList;
        if (planList.length > 0) {
            this.selectedMembershipId = planList[0].membershipId;
            this.amount = planList[0].balanceDue;
        }
    }

    get modalHeader() {
        return `Collect Due Payment — ${this.memberName || 'Member'}`;
    }

    get hasPlans() {
        return this.plans && this.plans.length > 0;
    }

    get hasMultiplePlans() {
        return this.plans && this.plans.length > 1;
    }

    get planOptions() {
        return this.plans.map((p) => ({
            label: `${p.name} • ${p.packageName || 'Plan'} (Due: ${this.formatInr(p.balanceDue)})`,
            value: p.membershipId
        }));
    }

    get selectedPlan() {
        return this.plans.find((p) => p.membershipId === this.selectedMembershipId) || null;
    }

    get formattedEndDate() {
        const iso = this.selectedPlan?.endDate;
        if (!iso) {
            return 'N/A';
        }
        const parts = iso.split('-');
        if (parts.length !== 3) {
            return iso;
        }
        const monIdx = parseInt(parts[1], 10) - 1;
        return `${parts[2]}-${MONTHS[monIdx] || parts[1]}-${parts[0]}`;
    }

    get formattedFee() {
        return this.formatInr(this.selectedPlan?.planAmount || 0);
    }

    get formattedPaid() {
        return this.formatInr(this.selectedPlan?.totalPaid || 0);
    }

    get formattedBalanceDue() {
        return this.formatInr(this.selectedPlan?.balanceDue || 0);
    }

    get numericAmount() {
        const val = Number(this.amount);
        return Number.isNaN(val) ? 0 : val;
    }

    get isAmountInvalid() {
        if (!this.selectedPlan) {
            return true;
        }
        return this.numericAmount <= 0 || this.numericAmount > Number(this.selectedPlan.balanceDue);
    }

    get remainingAfterPayment() {
        if (!this.selectedPlan) {
            return 0;
        }
        return Number(this.selectedPlan.balanceDue) - this.numericAmount;
    }

    get remainingHelperText() {
        if (!this.selectedPlan) {
            return '';
        }
        if (this.numericAmount <= 0) {
            return 'Enter an amount greater than ₹0.';
        }
        if (this.numericAmount > Number(this.selectedPlan.balanceDue)) {
            return `Amount cannot exceed ${this.formattedBalanceDue}.`;
        }
        if (this.remainingAfterPayment === 0) {
            return 'Fully Paid ✓';
        }
        return `Remaining Due after this payment: ${this.formatInr(this.remainingAfterPayment)}`;
    }

    get remainingHelperClass() {
        if (this.isAmountInvalid) {
            return 'slds-text-body_small slds-text-color_error slds-m-bottom_x-small';
        }
        if (this.remainingAfterPayment === 0) {
            return 'slds-text-body_small pay-fully-paid slds-m-bottom_x-small';
        }
        return 'slds-text-body_small slds-text-color_weak slds-m-bottom_x-small';
    }

    get paymentModeButtons() {
        return PAYMENT_MODES.map((m) => ({
            label: m,
            value: m,
            cssClass: m === this.paymentMode ? 'pay-pill pay-pill-active' : 'pay-pill'
        }));
    }

    get isSaveDisabled() {
        return this.isBusy || !this.hasPlans || this.isAmountInvalid || !this.paymentDate;
    }

    handlePlanChange(event) {
        this.selectedMembershipId = event.detail.value;
        if (this.selectedPlan) {
            this.amount = this.selectedPlan.balanceDue;
        }
    }

    handleAmountChange(event) {
        this.amount = event.detail.value;
    }

    handleModeSelect(event) {
        this.paymentMode = event.currentTarget.dataset.value;
    }

    handleDateChange(event) {
        this.paymentDate = event.detail.value;
    }

    handleNotesChange(event) {
        this.notes = event.detail.value;
    }

    handleCancel() {
        this.close({ saved: false });
    }

    async handleSave() {
        if (this.isSaveDisabled) {
            return;
        }
        this.isBusy = true;
        try {
            const res = await collectDuePayment({
                membershipId: this.selectedMembershipId,
                contactId: this.contactId,
                amount: this.numericAmount,
                paymentMode: this.paymentMode,
                paymentDate: this.paymentDate,
                notes: this.notes
            });
            const formattedAmt = this.formatInr(this.numericAmount);
            this.showToast(
                'Payment Collected',
                `${formattedAmt} collected from ${this.memberName} (${res.paymentNumber})`,
                'success'
            );
            this.close({ saved: true, contactId: this.contactId });
        } catch (error) {
            this.showToast('Payment Failed', this.extractError(error), 'error');
        } finally {
            this.isBusy = false;
        }
    }

    formatInr(val) {
        return new Intl.NumberFormat('en-IN', {
            style: 'currency',
            currency: 'INR',
            maximumFractionDigits: 0
        }).format(Number(val || 0));
    }

    extractError(error) {
        return error?.body?.message || error?.message || 'An unexpected error occurred.';
    }

    showToast(title, message, variant) {
        this.dispatchEvent(new ShowToastEvent({ title, message, variant }));
    }
}
