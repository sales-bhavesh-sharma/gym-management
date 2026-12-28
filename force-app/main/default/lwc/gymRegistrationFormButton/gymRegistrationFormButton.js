import { LightningElement, api } from 'lwc';

export default class GymRegistrationFormButton extends LightningElement {
    @api recordId;

    get isDisabled() {
        return !this.recordId;
    }

    handleDownloadPdf() {
        if (!this.recordId) {
            return;
        }
        const pdfUrl = `/apex/GymMemberRegistrationForm?id=${encodeURIComponent(this.recordId)}`;
        window.open(pdfUrl, '_blank', 'noopener,noreferrer');
    }
}
