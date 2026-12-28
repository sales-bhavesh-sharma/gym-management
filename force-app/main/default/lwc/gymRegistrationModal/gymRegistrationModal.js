import { api } from 'lwc';
import LightningModal from 'lightning/modal';

export default class GymRegistrationModal extends LightningModal {
    @api flowApiName = 'Gym_Member_Registration_Flow';
    @api modalTitle = 'Register / Search Client';

    handleStatusChange(event) {
        const status = event.detail.status;
        if (status === 'FINISHED' || status === 'FINISHED_SCREEN') {
            this.close('finished');
        }
    }
}
