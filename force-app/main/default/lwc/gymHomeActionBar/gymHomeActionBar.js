import { LightningElement } from 'lwc';
import { ShowToastEvent } from 'lightning/platformShowToastEvent';
import { loadScript } from 'lightning/platformResourceLoader';
import SHEETJS from '@salesforce/resourceUrl/sheetjs';
import GymRegistrationModal from 'c/gymRegistrationModal';
import getCashCollectionRangeData from '@salesforce/apex/GymExportController.getCashCollectionRangeData';
import getAttendanceRangeData from '@salesforce/apex/GymExportController.getAttendanceRangeData';
import getClientDetailsExport from '@salesforce/apex/GymExportController.getClientDetailsExport';
import {
    downloadWorkbook,
    buildMonthlyAttendanceRows,
    buildCashCollectionRows,
    buildClientDetailsRows
} from './csvExportUtil';

const MONTH_OPTIONS = [
    { label: 'Jan', value: '1' },
    { label: 'Feb', value: '2' },
    { label: 'Mar', value: '3' },
    { label: 'Apr', value: '4' },
    { label: 'May', value: '5' },
    { label: 'Jun', value: '6' },
    { label: 'Jul', value: '7' },
    { label: 'Aug', value: '8' },
    { label: 'Sep', value: '9' },
    { label: 'Oct', value: '10' },
    { label: 'Nov', value: '11' },
    { label: 'Dec', value: '12' }
];

const MONTH_SHORT_NAMES = [
    'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
    'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'
];

const PERIOD_TYPE_OPTIONS = [
    { label: 'Current Month', value: 'current_month' },
    { label: 'Specific Month (Month & Year)', value: 'specific_month' },
    { label: 'Financial Year (Apr – Mar)', value: 'financial_year' },
    { label: 'Calendar Year (Jan – Dec)', value: 'calendar_year' },
    { label: 'Custom Month Range', value: 'custom_range' }
];

const MAX_CUSTOM_MONTHS = 36;

export default class GymHomeActionBar extends LightningElement {
    showExportModal = false;
    exportType = '';
    isExporting = false;
    includeExpired = true;
    sheetJsLoaded = false;

    periodType = 'current_month';
    selectedMonth;
    selectedYear;
    selectedFyStartYear;
    selectedCalendarYear;
    fromMonth;
    fromYear;
    toMonth;
    toYear;

    connectedCallback() {
        const now = new Date();
        const curMonth = now.getMonth() + 1;
        const curYear = now.getFullYear();
        const defaultFyStart = curMonth >= 4 ? curYear : curYear - 1;

        this.selectedMonth = String(curMonth);
        this.selectedYear = String(curYear);
        this.selectedCalendarYear = String(curYear);
        this.selectedFyStartYear = String(defaultFyStart);
        this.fromMonth = String(curMonth);
        this.fromYear = String(curYear);
        this.toMonth = String(curMonth);
        this.toYear = String(curYear);

        loadScript(this, SHEETJS)
            .then(() => {
                this.sheetJsLoaded = true;
            })
            .catch((error) => {
                this.showToast(
                    'Warning',
                    error?.message || 'Failed to load Excel export library.',
                    'warning'
                );
            });
    }

    get periodTypeOptions() {
        return PERIOD_TYPE_OPTIONS;
    }

    get monthOptions() {
        return MONTH_OPTIONS;
    }

    get yearOptions() {
        const currentYear = new Date().getFullYear();
        const options = [];
        for (let y = currentYear; y >= currentYear - 5; y--) {
            options.push({ label: String(y), value: String(y) });
        }
        return options;
    }

    get financialYearOptions() {
        const now = new Date();
        const curMonth = now.getMonth() + 1;
        const curYear = now.getFullYear();
        const currentFyStart = curMonth >= 4 ? curYear : curYear - 1;
        const options = [];
        for (let i = 0; i < 5; i++) {
            const fyStart = currentFyStart - i;
            const fyEndShort = String(fyStart + 1).slice(-2);
            options.push({
                label: `FY ${fyStart}-${fyEndShort} (Apr ${fyStart} – Mar ${fyStart + 1})`,
                value: String(fyStart)
            });
        }
        return options;
    }

    get isRangeExportModal() {
        return this.exportType === 'monthly_attendance' || this.exportType === 'cash_collection';
    }

    get isClientDetailsModal() {
        return this.exportType === 'client_details';
    }

    get isSpecificMonth() {
        return this.periodType === 'specific_month';
    }

    get isFinancialYear() {
        return this.periodType === 'financial_year';
    }

    get isCalendarYear() {
        return this.periodType === 'calendar_year';
    }

    get isCustomRange() {
        return this.periodType === 'custom_range';
    }

    get exportModalTitle() {
        if (this.exportType === 'monthly_attendance') {
            return 'Export Monthly Attendance';
        }
        if (this.exportType === 'cash_collection') {
            return 'Export Cash Collection';
        }
        return 'Export Client Details';
    }

    get resolvedRange() {
        const now = new Date();
        const curMonth = now.getMonth() + 1;
        const curYear = now.getFullYear();

        if (this.periodType === 'current_month') {
            return {
                startYear: curYear,
                startMonth: curMonth,
                endYear: curYear,
                endMonth: curMonth
            };
        }
        if (this.periodType === 'specific_month') {
            const m = parseInt(this.selectedMonth, 10);
            const y = parseInt(this.selectedYear, 10);
            return { startYear: y, startMonth: m, endYear: y, endMonth: m };
        }
        if (this.periodType === 'financial_year') {
            const fyStart = parseInt(this.selectedFyStartYear, 10);
            return {
                startYear: fyStart,
                startMonth: 4,
                endYear: fyStart + 1,
                endMonth: 3
            };
        }
        if (this.periodType === 'calendar_year') {
            const y = parseInt(this.selectedCalendarYear, 10);
            return { startYear: y, startMonth: 1, endYear: y, endMonth: 12 };
        }
        return {
            startYear: parseInt(this.fromYear, 10),
            startMonth: parseInt(this.fromMonth, 10),
            endYear: parseInt(this.toYear, 10),
            endMonth: parseInt(this.toMonth, 10)
        };
    }

    get monthSpanCount() {
        const r = this.resolvedRange;
        return (r.endYear - r.startYear) * 12 + (r.endMonth - r.startMonth) + 1;
    }

    get rangeValidationError() {
        if (!this.isRangeExportModal || this.periodType !== 'custom_range') {
            return '';
        }
        const span = this.monthSpanCount;
        if (span <= 0) {
            return '"From" month/year cannot be after "To" month/year.';
        }
        if (span > MAX_CUSTOM_MONTHS) {
            return `Custom range cannot exceed ${MAX_CUSTOM_MONTHS} months (selected: ${span} months).`;
        }
        return '';
    }

    get isDownloadDisabled() {
        return this.isExporting || Boolean(this.rangeValidationError);
    }

    get rangeSummaryText() {
        const r = this.resolvedRange;
        const span = this.monthSpanCount;
        if (span <= 0) {
            return 'Invalid date range';
        }
        const startLabel = `${MONTH_SHORT_NAMES[r.startMonth - 1]} ${r.startYear}`;
        const endLabel = `${MONTH_SHORT_NAMES[r.endMonth - 1]} ${r.endYear}`;
        const rangeLabel = span === 1 ? startLabel : `${startLabel} – ${endLabel}`;
        const tabMode = span === 1 ? '1 month • Single-tab .xlsx' : `${span} months • Multi-tab .xlsx`;
        return `${rangeLabel} (${tabMode})`;
    }

    async handleOpenRegistration() {
        const result = await GymRegistrationModal.open({
            size: 'medium',
            description: 'Register, renew, or reactivate a Body Zone gym member',
            flowApiName: 'Gym_Member_Registration_Flow',
            modalTitle: 'Register / Search Client'
        });

        if (result === 'finished') {
            this.showToast('Success', 'Membership registration completed.', 'success');
        }
    }

    handleExportMenuSelect(event) {
        this.exportType = event.detail.value;
        this.periodType = 'current_month';
        this.includeExpired = true;
        this.showExportModal = true;
    }

    handleCloseExportModal() {
        if (!this.isExporting) {
            this.showExportModal = false;
        }
    }

    handlePeriodTypeChange(event) {
        this.periodType = event.detail.value;
    }

    handleMonthChange(event) {
        this.selectedMonth = event.detail.value;
    }

    handleYearChange(event) {
        this.selectedYear = event.detail.value;
    }

    handleFyChange(event) {
        this.selectedFyStartYear = event.detail.value;
    }

    handleCalendarYearChange(event) {
        this.selectedCalendarYear = event.detail.value;
    }

    handleFromMonthChange(event) {
        this.fromMonth = event.detail.value;
    }

    handleFromYearChange(event) {
        this.fromYear = event.detail.value;
    }

    handleToMonthChange(event) {
        this.toMonth = event.detail.value;
    }

    handleToYearChange(event) {
        this.toYear = event.detail.value;
    }

    handleIncludeExpiredChange(event) {
        this.includeExpired = event.target.checked;
    }

    buildExportFilename(prefix) {
        const r = this.resolvedRange;
        if (this.periodType === 'current_month' || this.periodType === 'specific_month') {
            return `${prefix}_${MONTH_SHORT_NAMES[r.startMonth - 1]}_${r.startYear}.xlsx`;
        }
        if (this.periodType === 'financial_year') {
            const fyEndShort = String(r.startYear + 1).slice(-2);
            return `${prefix}_FY${r.startYear}-${fyEndShort}.xlsx`;
        }
        if (this.periodType === 'calendar_year') {
            return `${prefix}_${r.startYear}.xlsx`;
        }
        const fromTag = `${MONTH_SHORT_NAMES[r.startMonth - 1]}${r.startYear}`;
        const toTag = `${MONTH_SHORT_NAMES[r.endMonth - 1]}${r.endYear}`;
        return `${prefix}_${fromTag}_to_${toTag}.xlsx`;
    }

    async handleDownloadExport() {
        if (this.rangeValidationError) {
            return;
        }
        if (!this.sheetJsLoaded && !window.XLSX) {
            await loadScript(this, SHEETJS);
            this.sheetJsLoaded = true;
        }

        this.isExporting = true;
        try {
            const r = this.resolvedRange;

            if (this.exportType === 'monthly_attendance') {
                const sheetList = await getAttendanceRangeData(r);
                if (!sheetList || sheetList.length === 0) {
                    this.showToast(
                        'No Records',
                        'No attendance records found for the selected period.',
                        'info'
                    );
                    return;
                }
                const sheets = sheetList.map((sheet) => ({
                    tabName: sheet.tabName,
                    aoa: buildMonthlyAttendanceRows(sheet)
                }));
                const filename = this.buildExportFilename('Monthly_Attendance');
                downloadWorkbook(filename, sheets);
                this.showToast('Export Complete', `Downloaded ${filename}`, 'success');
                this.showExportModal = false;
            } else if (this.exportType === 'cash_collection') {
                const sheetList = await getCashCollectionRangeData(r);
                if (!sheetList || sheetList.length === 0) {
                    this.showToast(
                        'No Records',
                        'No cash collection records found for the selected period.',
                        'info'
                    );
                    return;
                }
                const sheets = sheetList.map((sheet) => ({
                    tabName: sheet.tabName,
                    aoa: buildCashCollectionRows(sheet.rows)
                }));
                const filename = this.buildExportFilename('Cash_Collection');
                downloadWorkbook(filename, sheets);
                this.showToast('Export Complete', `Downloaded ${filename}`, 'success');
                this.showExportModal = false;
            } else if (this.exportType === 'client_details') {
                const records = await getClientDetailsExport({ includeExpired: this.includeExpired });
                if (!records || records.length === 0) {
                    this.showToast('No Records', 'No client records found to export.', 'info');
                    return;
                }
                const todayIso = new Date().toISOString().slice(0, 10);
                const filename = `Client_Details_${todayIso}.xlsx`;
                downloadWorkbook(filename, [
                    { tabName: 'Client Details', aoa: buildClientDetailsRows(records) }
                ]);
                this.showToast('Export Complete', `Downloaded ${filename}`, 'success');
                this.showExportModal = false;
            }
        } catch (error) {
            const msg = error?.body?.message || error?.message || 'Failed to export workbook.';
            this.showToast('Export Failed', msg, 'error');
        } finally {
            this.isExporting = false;
        }
    }

    showToast(title, message, variant) {
        this.dispatchEvent(new ShowToastEvent({ title, message, variant }));
    }
}
