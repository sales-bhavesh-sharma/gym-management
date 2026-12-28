import { LightningElement, wire } from 'lwc';
import { NavigationMixin } from 'lightning/navigation';
import { ShowToastEvent } from 'lightning/platformShowToastEvent';
import LightningConfirm from 'lightning/confirm';
import { refreshApex } from '@salesforce/apex';
import {
    MessageContext,
    publish,
    subscribe,
    unsubscribe,
    APPLICATION_SCOPE
} from 'lightning/messageService';
import GYM_PAYMENT_SYNC from '@salesforce/messageChannel/GymPaymentSync__c';
import GymCollectPaymentModal from 'c/gymCollectPaymentModal';
import getDailyAttendance from '@salesforce/apex/GymAttendanceController.getDailyAttendance';
import checkInMember from '@salesforce/apex/GymAttendanceController.checkInMember';
import checkOutMember from '@salesforce/apex/GymAttendanceController.checkOutMember';
import undoCheckIn from '@salesforce/apex/GymAttendanceController.undoCheckIn';
import markDateAsHoliday from '@salesforce/apex/GymAttendanceController.markDateAsHoliday';
import getMonthlyMatrixForExport from '@salesforce/apex/GymAttendanceController.getMonthlyMatrixForExport';

export default class GymDailyAttendance extends NavigationMixin(LightningElement) {
    selectedDate = this.getTodayIso();
    searchTerm = '';
    members = [];
    isHoliday = false;
    checkInSeqMap = {};
    seqCounter = 0;
    wiredAttendanceResult;
    subscription = null;

    @wire(MessageContext)
    messageContext;

    connectedCallback() {
        this.subscribeToPaymentSync();
    }

    disconnectedCallback() {
        if (this.subscription) {
            unsubscribe(this.subscription);
            this.subscription = null;
        }
    }

    subscribeToPaymentSync() {
        if (this.subscription || !this.messageContext) {
            return;
        }
        this.subscription = subscribe(
            this.messageContext,
            GYM_PAYMENT_SYNC,
            (message) => {
                if (message && message.actionType === 'PAYMENT_COLLECTED' && this.wiredAttendanceResult) {
                    refreshApex(this.wiredAttendanceResult);
                }
            },
            { scope: APPLICATION_SCOPE }
        );
    }

    async handleCollectDue(event) {
        const contactId = event.currentTarget.dataset.id;
        const memberName = event.currentTarget.dataset.name;
        if (!contactId) {
            return;
        }
        const result = await GymCollectPaymentModal.open({
            size: 'small',
            description: `Collect due payment from ${memberName}`,
            contactId,
            memberName
        });
        if (result && result.saved) {
            if (this.wiredAttendanceResult) {
                await refreshApex(this.wiredAttendanceResult);
            }
            publish(this.messageContext, GYM_PAYMENT_SYNC, {
                contactId: result.contactId,
                actionType: 'PAYMENT_COLLECTED'
            });
        }
    }

    getTodayIso() {
        const now = new Date();
        const yyyy = now.getFullYear();
        const mm = String(now.getMonth() + 1).padStart(2, '0');
        const dd = String(now.getDate()).padStart(2, '0');
        return `${yyyy}-${mm}-${dd}`;
    }

    getNowFormattedTime() {
        return new Date().toLocaleTimeString('en-US', {
            hour: '2-digit',
            minute: '2-digit',
            hour12: true
        });
    }

    get currentMonthYear() {
        return this.selectedDate ? this.selectedDate.slice(0, 7) : this.getTodayIso().slice(0, 7);
    }

    @wire(getDailyAttendance, { selectedDate: '$selectedDate' })
    wiredAttendance(result) {
        this.wiredAttendanceResult = result;
        if (result.data) {
            this.isHoliday = Boolean(result.data.isHoliday);
            this.members = (result.data.members || []).map((item) => this.decorateMember(item));
        } else if (result.error) {
            this.showToast('Error', this.extractErrorMessage(result.error), 'error');
        }
    }

    decorateMember(item) {
        const status = item.status || '';
        const pendingDue = item.pendingDue || 0;
        const checkInTime = item.checkInTime || '';
        const checkOutTime = item.checkOutTime || '';
        return {
            ...item,
            status,
            checkInTime,
            checkOutTime,
            hasDue: pendingDue > 0,
            isCheckedIn: status === 'P',
            hasCheckOut: Boolean(checkOutTime)
        };
    }

    get checkedInMembers() {
        return this.members
            .filter((m) => m.isCheckedIn)
            .sort((a, b) => {
                const seqA = this.checkInSeqMap[a.memberId] || 0;
                const seqB = this.checkInSeqMap[b.memberId] || 0;
                if (seqA !== seqB) {
                    return seqB - seqA;
                }
                return (b.checkInTime || '').localeCompare(a.checkInTime || '');
            });
    }

    get hasCheckedInMembers() {
        return this.checkedInMembers.length > 0;
    }

    get checkedInCount() {
        return this.checkedInMembers.length;
    }

    get currentlyInsideCount() {
        return this.checkedInMembers.filter((m) => !m.hasCheckOut).length;
    }

    get showSearchResults() {
        return !this.isHoliday && (this.searchTerm || '').trim().length >= 2;
    }

    get searchMatches() {
        const q = (this.searchTerm || '').trim().toLowerCase();
        if (q.length < 2) {
            return [];
        }
        return this.members
            .filter(
                (m) =>
                    (m.memberName && m.memberName.toLowerCase().includes(q)) ||
                    (m.phone && m.phone.toLowerCase().includes(q))
            )
            .slice(0, 10);
    }

    get hasSearchMatches() {
        return this.searchMatches.length > 0;
    }

    handleDateChange(event) {
        this.selectedDate = event.target.value;
        this.searchTerm = '';
        this.checkInSeqMap = {};
    }

    handleSearchChange(event) {
        this.searchTerm = event.target.value;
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

    async handleCheckIn(event) {
        const contactId = event.currentTarget.dataset.id;
        const target = this.members.find((m) => m.memberId === contactId);
        if (!target) return;

        const nowTime = this.getNowFormattedTime();
        this.seqCounter += 1;
        this.checkInSeqMap = { ...this.checkInSeqMap, [contactId]: this.seqCounter };
        this.searchTerm = '';

        // Optimistic update
        this.members = this.members.map((m) =>
            m.memberId === contactId
                ? this.decorateMember({ ...m, status: 'P', checkInTime: nowTime, checkOutTime: '' })
                : m
        );

        try {
            await checkInMember({
                contactId,
                targetDate: this.selectedDate,
                checkInTime: nowTime
            });
            this.showToast('Checked In', `${target.memberName} checked in at ${nowTime}.`, 'success');
            refreshApex(this.wiredAttendanceResult);
        } catch (error) {
            this.members = this.members.map((m) =>
                m.memberId === contactId ? this.decorateMember(target) : m
            );
            this.showToast('Check-In Failed', this.extractErrorMessage(error), 'error');
        }
    }

    async handleCheckOut(event) {
        const contactId = event.currentTarget.dataset.id;
        const target = this.members.find((m) => m.memberId === contactId);
        if (!target) return;

        const nowTime = this.getNowFormattedTime();

        // Optimistic update
        this.members = this.members.map((m) =>
            m.memberId === contactId ? this.decorateMember({ ...m, checkOutTime: nowTime }) : m
        );

        try {
            await checkOutMember({
                contactId,
                targetDate: this.selectedDate,
                checkOutTime: nowTime
            });
            this.showToast('Checked Out', `${target.memberName} checked out at ${nowTime}.`, 'success');
            refreshApex(this.wiredAttendanceResult);
        } catch (error) {
            this.members = this.members.map((m) =>
                m.memberId === contactId ? this.decorateMember(target) : m
            );
            this.showToast('Check-Out Failed', this.extractErrorMessage(error), 'error');
        }
    }

    async handleUndoCheckIn(event) {
        const contactId = event.currentTarget.dataset.id;
        const target = this.members.find((m) => m.memberId === contactId);
        if (!target) return;

        // Optimistic update
        this.members = this.members.map((m) =>
            m.memberId === contactId
                ? this.decorateMember({ ...m, status: '', checkInTime: '', checkOutTime: '' })
                : m
        );

        try {
            await undoCheckIn({
                contactId,
                targetDate: this.selectedDate
            });
            this.showToast('Check-In Removed', `Removed check-in for ${target.memberName}.`, 'info');
            refreshApex(this.wiredAttendanceResult);
        } catch (error) {
            this.members = this.members.map((m) =>
                m.memberId === contactId ? this.decorateMember(target) : m
            );
            this.showToast('Undo Failed', this.extractErrorMessage(error), 'error');
        }
    }

    async handleMarkHoliday() {
        const confirmed = await LightningConfirm.open({
            message: `Mark ${this.selectedDate} as a Gym Holiday for all active members?`,
            variant: 'header',
            label: 'Confirm Gym Holiday'
        });
        if (!confirmed) return;

        try {
            await markDateAsHoliday({ targetDate: this.selectedDate, isHoliday: true });
            this.isHoliday = true;
            this.searchTerm = '';
            this.showToast('Holiday Marked', `${this.selectedDate} marked as Gym Holiday.`, 'success');
            refreshApex(this.wiredAttendanceResult);
        } catch (error) {
            this.showToast('Holiday Update Failed', this.extractErrorMessage(error), 'error');
        }
    }

    async handleRemoveHoliday() {
        try {
            await markDateAsHoliday({ targetDate: this.selectedDate, isHoliday: false });
            this.isHoliday = false;
            this.showToast('Holiday Removed', `Removed Holiday status for ${this.selectedDate}.`, 'info');
            refreshApex(this.wiredAttendanceResult);
        } catch (error) {
            this.showToast('Holiday Update Failed', this.extractErrorMessage(error), 'error');
        }
    }

    async handleExportCsv() {
        try {
            const monthYear = this.currentMonthYear;
            const [yearStr, monthStr] = monthYear.split('-');
            const yearNum = Number(yearStr);
            const monthNum = Number(monthStr);
            const daysInMonth = new Date(yearNum, monthNum, 0).getDate();

            const today = new Date();
            const todayZero = new Date(today.getFullYear(), today.getMonth(), today.getDate());

            const records = await getMonthlyMatrixForExport({ monthYear });
            const headers = ['Member Name', 'Phone'];
            for (let d = 1; d <= 31; d++) {
                headers.push(String(d));
            }
            headers.push('Total Present', 'Total Absent', 'Total Holiday');

            // Detect holiday days across month records so unmarked days on holidays export as H
            const holidayDays = new Set();
            for (const rec of records || []) {
                const logMap = rec.Daily_Log_JSON__c ? JSON.parse(rec.Daily_Log_JSON__c) : {};
                for (let d = 1; d <= daysInMonth; d++) {
                    const entry = logMap[String(d)];
                    const st = typeof entry === 'string' ? entry : entry && (entry.status || entry.s);
                    if (st === 'H') {
                        holidayDays.add(d);
                    }
                }
            }

            const csvRows = [headers.join(',')];
            for (const rec of records || []) {
                const logMap = rec.Daily_Log_JSON__c ? JSON.parse(rec.Daily_Log_JSON__c) : {};
                const name = rec.Member__r ? rec.Member__r.Name : '';
                const phone = rec.Member__r ? rec.Member__r.Phone || '' : '';
                const row = [this.escapeCsv(name), this.escapeCsv(phone)];

                let absentCalc = 0;
                for (let d = 1; d <= 31; d++) {
                    if (d > daysInMonth) {
                        row.push('');
                        continue;
                    }
                    const entry = logMap[String(d)];
                    let statusVal = typeof entry === 'string' ? entry : entry && (entry.status || entry.s);
                    if (!statusVal) {
                        const cellDate = new Date(yearNum, monthNum - 1, d);
                        if (holidayDays.has(d)) {
                            statusVal = 'H';
                        } else if (cellDate <= todayZero) {
                            statusVal = 'A';
                            absentCalc += 1;
                        } else {
                            statusVal = '';
                        }
                    } else if (statusVal === 'A') {
                        absentCalc += 1;
                    }
                    row.push(this.escapeCsv(statusVal));
                }

                row.push(
                    String(rec.Total_Present_Days__c || 0),
                    String(Math.max(rec.Total_Absent_Days__c || 0, absentCalc)),
                    String(rec.Total_Holiday_Days__c || 0)
                );
                csvRows.push(row.join(','));
            }

            const blob = new Blob(['\uFEFF' + csvRows.join('\n')], { type: 'text/plain' });
            const url = URL.createObjectURL(blob);
            const link = document.createElement('a');
            link.href = url;
            link.download = `Body_Zone_Attendance_${monthYear}.csv`;
            document.body.appendChild(link);
            link.click();
            document.body.removeChild(link);
            URL.revokeObjectURL(url);
        } catch (error) {
            this.showToast('Export Failed', this.extractErrorMessage(error), 'error');
        }
    }

    escapeCsv(val) {
        const str = String(val == null ? '' : val);
        if (str.includes(',') || str.includes('"') || str.includes('\n')) {
            return `"${str.replace(/"/g, '""')}"`;
        }
        return str;
    }

    extractErrorMessage(error) {
        if (error && error.body && error.body.message) {
            return error.body.message;
        }
        return error && error.message ? error.message : 'An unexpected error occurred.';
    }

    showToast(title, message, variant) {
        this.dispatchEvent(new ShowToastEvent({ title, message, variant }));
    }
}
