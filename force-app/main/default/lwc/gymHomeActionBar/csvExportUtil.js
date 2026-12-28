const DAY_NAMES = ['SUN', 'MON', 'TUE', 'WED', 'THU', 'FRI', 'SAT'];

/**
 * Formats an ISO date string (YYYY-MM-DD) as DD-MM-YY.
 */
export function formatDdMmYy(isoDate) {
    if (!isoDate || typeof isoDate !== 'string') {
        return '';
    }
    const parts = isoDate.split('-');
    if (parts.length !== 3) {
        return isoDate;
    }
    return `${parts[2]}-${parts[1]}-${parts[0].slice(-2)}`;
}

/**
 * Triggers an LWS-safe binary .xlsx download using SheetJS.
 */
export function downloadWorkbook(filename, sheets) {
    const XLSX = window.XLSX;
    if (!XLSX) {
        throw new Error('Excel export library is still loading. Please try again.');
    }

    const wb = XLSX.utils.book_new();
    sheets.forEach((sheet) => {
        const ws = XLSX.utils.aoa_to_sheet(sheet.aoa);
        const safeTabName = (sheet.tabName || 'Sheet1').slice(0, 31);
        XLSX.utils.book_append_sheet(wb, ws, safeTabName);
    });

    const wbout = XLSX.write(wb, { bookType: 'xlsx', type: 'array' });
    const blob = new Blob([wbout], { type: 'application/octet-stream' });
    const url = URL.createObjectURL(blob);
    const link = document.createElement('a');
    link.href = url;
    link.setAttribute('download', filename);
    document.body.appendChild(link);
    link.click();
    document.body.removeChild(link);
    URL.revokeObjectURL(url);
}

/**
 * Builds the Monthly Attendance 2D array for a single month sheet.
 */
export function buildMonthlyAttendanceRows(exportData) {
    const { year, month, daysInMonth, rows } = exportData;
    const today = new Date();
    const todayMidnight = new Date(today.getFullYear(), today.getMonth(), today.getDate());

    const headerDateRow = ['DATE'];
    const headerDayRow = ['MEMBER NAME'];
    for (let d = 1; d <= daysInMonth; d++) {
        headerDateRow.push(String(d));
        const dt = new Date(year, month - 1, d);
        headerDayRow.push(DAY_NAMES[dt.getDay()]);
    }

    const holidayDays = new Set();
    for (let d = 1; d <= daysInMonth; d++) {
        const key = String(d);
        if (rows.some((r) => r.dailyStatusMap && r.dailyStatusMap[key] === 'H')) {
            holidayDays.add(key);
        }
    }

    const aoa = [headerDateRow, headerDayRow];
    rows.forEach((memberRow) => {
        const row = [memberRow.memberName || ''];
        const statusMap = memberRow.dailyStatusMap || {};
        for (let d = 1; d <= daysInMonth; d++) {
            const key = String(d);
            const cellDate = new Date(year, month - 1, d);
            const explicitStatus = statusMap[key];
            if (explicitStatus === 'P' || explicitStatus === 'H' || explicitStatus === 'A') {
                row.push(explicitStatus);
            } else if (holidayDays.has(key)) {
                row.push('H');
            } else if (cellDate <= todayMidnight) {
                row.push('A');
            } else {
                row.push('');
            }
        }
        aoa.push(row);
    });

    return aoa;
}

/**
 * Builds the Cash Collection 2D array for a single month sheet.
 */
export function buildCashCollectionRows(records) {
    const header = [
        'DATE',
        'NAME',
        'AMOUNT',
        'MODE OF PAYMENT',
        'PACKAGE',
        'REMARK',
        'DUE DATE',
        'DUE STATUS'
    ];
    const aoa = [header];
    records.forEach((r) => {
        aoa.push([
            formatDdMmYy(r.paymentDate),
            r.memberName || '',
            r.amount !== null && r.amount !== undefined ? Number(r.amount) : '',
            r.modeOfPayment || '',
            r.packageName || '',
            r.remark || '',
            formatDdMmYy(r.dueDate),
            r.dueStatus || ''
        ]);
    });
    return aoa;
}

/**
 * Builds the 18-column Client Details 2D array.
 */
export function buildClientDetailsRows(records) {
    const header = [
        'Member Name',
        'Gender',
        'DOB',
        'Phone No.',
        'Address',
        'DOJ',
        'END MEMBERSHIP',
        'Payment Status',
        'Added By',
        'Added Date',
        'Status Remarks',
        'Member Note',
        'Trainer Name',
        'Reference Name',
        'Conct Person Name',
        'Relation',
        'Conct Person Number',
        'Conct Person Email'
    ];
    const aoa = [header];
    records.forEach((r) => {
        aoa.push([
            r.memberName || '',
            r.gender || '',
            formatDdMmYy(r.dob),
            r.phone || '',
            r.address || '',
            formatDdMmYy(r.doj),
            formatDdMmYy(r.endMembership),
            r.paymentStatus || '',
            r.addedBy || '',
            formatDdMmYy(r.addedDate),
            r.statusRemarks || '',
            r.memberNote || '',
            r.trainerName || '',
            r.referenceName || '',
            r.contactPersonName || '',
            r.relation || '',
            r.contactPersonNumber || '',
            r.contactPersonEmail || ''
        ]);
    });
    return aoa;
}
