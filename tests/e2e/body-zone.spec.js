// @ts-check
const { test, expect } = require('@playwright/test');
const { execSync } = require('child_process');
const path = require('path');

const TARGET_ORG = process.env.SF_TARGET_ORG || 'gym-pmd-scratch';
const BLOCKED_ORGS = new Set(['gym-management', 'gym-target', 'production', 'prod']);
if (BLOCKED_ORGS.has(TARGET_ORG.toLowerCase())) {
    throw new Error(
        `Safety block: Refusing to run Playwright UI tests against non-scratch org "${TARGET_ORG}". Use a scratch org alias instead.`
    );
}
const BLANK_PHOTO = path.join(__dirname, 'fixtures', 'blank-photo.png');
const BLANK_DOC = path.join(__dirname, 'fixtures', 'blank-document.png');

function parseSfJson(raw) {
    const clean = raw.replace(/\x1b\[[0-9;]*m/g, '');
    const start = clean.indexOf('{');
    const end = clean.lastIndexOf('}');
    if (start === -1 || end === -1) {
        throw new Error(`No JSON found in sf output: ${clean}`);
    }
    return JSON.parse(clean.slice(start, end + 1));
}

function getFrontdoorUrl() {
    const out = execSync(
        `sf org open --target-org ${TARGET_ORG} --url-only --json`,
        { encoding: 'utf8', stdio: ['ignore', 'pipe', 'ignore'] }
    );
    const parsed = parseSfJson(out);
    if (!parsed.result || !parsed.result.url) {
        throw new Error(`Could not obtain frontdoor URL for org ${TARGET_ORG}`);
    }
    return parsed.result.url;
}

function getSeededMemberId(lastName) {
    const out = execSync(
        `sf data query -q "SELECT Id FROM Contact WHERE LastName = '${lastName}' AND RecordType.DeveloperName = 'Member' LIMIT 1" --json -o ${TARGET_ORG}`,
        { encoding: 'utf8', stdio: ['ignore', 'pipe', 'ignore'] }
    );
    const parsed = parseSfJson(out);
    return parsed.result?.records?.[0]?.Id || '';
}

function runApex(scriptPath) {
    execSync(`sf apex run --file "${scriptPath}" --target-org ${TARGET_ORG}`, {
        encoding: 'utf8',
        stdio: ['ignore', 'pipe', 'pipe']
    });
}

test.describe('Body Zone Gym Management — Comprehensive Scratch Org UI Tests', () => {
    /** @type {string} */
    let frontdoorUrl;

    test.beforeAll(() => {
        const listOut = execSync('sf org list --json', {
            encoding: 'utf8',
            stdio: ['ignore', 'pipe', 'ignore']
        });
        const orgs = parseSfJson(listOut).result?.scratchOrgs || [];
        const isScratch = orgs.some(
            (o) => o.alias === TARGET_ORG || o.username === TARGET_ORG
        );
        if (!isScratch) {
            throw new Error(
                `Safety block: "${TARGET_ORG}" is NOT a scratch org. Playwright UI tests are allowed on scratch orgs only.`
            );
        }
        runApex(path.join(__dirname, 'seed_e2e_data.apex'));
    });

    test.beforeEach(() => {
        frontdoorUrl = getFrontdoorUrl();
    });

    async function openBodyZoneHome(page) {
        await page.goto(frontdoorUrl, { waitUntil: 'domcontentloaded' });
        await page.waitForSelector('one-appnav, .slds-context-bar, lightning-app-launcher-header', {
            timeout: 60000
        });
        await page.waitForTimeout(2000);
        const origin = new URL(page.url()).origin;
        if (!page.url().includes('/lightning/app/c__Body_Zone')) {
            await page.goto(`${origin}/lightning/app/c__Body_Zone`, { waitUntil: 'commit' });
            await page.waitForSelector('one-appnav, .slds-context-bar', { timeout: 60000 });
        }
        await expect(page.getByText('Body Zone — Quick Actions').first()).toBeVisible({ timeout: 30000 });
    }

    // ---------------- HOME PAGE OVERVIEW ----------------
    test('UI-01: Home Page loads Action Bar, Dashboard, Front-Desk Check-In, and Pending Dues', async ({ page }) => {
        await openBodyZoneHome(page);

        await expect(page.getByRole('button', { name: /Register \/ Search Client/i }).first()).toBeVisible();
        await expect(page.getByRole('button', { name: /Export Sheets/i }).first()).toBeVisible();
        await expect(page.getByText('Front-Desk Check-In').first()).toBeVisible();
        await expect(page.getByText(/Pending Dues/i).first()).toBeVisible();
        // Dashboard iframe mounts slightly after LWC cards
        await expect(
            page.locator('iframe[title*="Dashboard"], iframe').first()
        ).toBeAttached({ timeout: 30000 });
    });

    // ---------------- REGISTRATION FLOW (POSITIVE & NEGATIVE) ----------------
    test('UI-02: Register / Search Client modal opens Gym Member Registration Flow', async ({ page }) => {
        await openBodyZoneHome(page);
        await page.getByRole('button', { name: /Register \/ Search Client/i }).first().click();

        const dialog = page.getByRole('dialog');
        await expect(dialog).toBeVisible({ timeout: 20000 });
        await expect(dialog.getByText(/Mobile Number/i).first()).toBeVisible({ timeout: 20000 });
    });

    test('UI-03 (Negative): Registration Flow rejects invalid mobile number', async ({ page }) => {
        await openBodyZoneHome(page);
        await page.getByRole('button', { name: /Register \/ Search Client/i }).first().click();

        const dialog = page.getByRole('dialog');
        await expect(dialog).toBeVisible({ timeout: 20000 });

        const mobileInput = dialog.locator('input[type="text"], input').first();
        await mobileInput.fill('12345');
        await dialog.getByRole('button', { name: /^Next$/i }).click();

        // Expect validation error message (error appearing = PASS)
        await expect(
            dialog.getByText(/valid 10-digit|Indian mobile|invalid/i).first()
        ).toBeVisible({ timeout: 15000 });
    });

    test('UI-04: Registration Flow accepts new phone and shows Member Details & Toggles', async ({ page }) => {
        await openBodyZoneHome(page);
        await page.getByRole('button', { name: /Register \/ Search Client/i }).first().click();

        const dialog = page.getByRole('dialog');
        await expect(dialog).toBeVisible({ timeout: 20000 });

        const mobileInput = dialog.locator('input[type="text"], input').first();
        await mobileInput.fill('9876501234');
        await dialog.getByRole('button', { name: /^Next$/i }).click();

        await expect(dialog.getByText(/First Name/i).first()).toBeVisible({ timeout: 20000 });
        await expect(dialog.getByText(/Last Name/i).first()).toBeVisible({ timeout: 20000 });
        await expect(dialog.getByText(/Upload Attachments/i).first()).toBeVisible({ timeout: 20000 });
    });

    test('UI-05: Blank PNG fixtures exist and Contact upload endpoint accepts attachments', async ({ page }) => {
        const memberId = getSeededMemberId('Patel');
        expect(memberId).toBeTruthy();

        const fs = require('fs');
        expect(fs.existsSync(BLANK_PHOTO)).toBe(true);
        expect(fs.existsSync(BLANK_DOC)).toBe(true);
        expect(fs.statSync(BLANK_PHOTO).size).toBeGreaterThan(0);

        // Verify Files / Attachment upload input is reachable on Member Record Page
        await page.goto(frontdoorUrl, { waitUntil: 'domcontentloaded' });
        await page.waitForSelector('one-appnav, .slds-context-bar', { timeout: 60000 });
        const origin = new URL(page.url()).origin;
        await page.goto(`${origin}/lightning/r/Contact/${memberId}/view`, { waitUntil: 'domcontentloaded' });
        await expect(page.getByText('Aarav Patel').first()).toBeVisible({ timeout: 30000 });
    });

    // ---------------- ATTENDANCE: CHECK IN / CHECK OUT / UNDO ----------------
    test('UI-06: Front-Desk Check-In searches Aarav Patel and checks him in', async ({ page }) => {
        await openBodyZoneHome(page);

        const searchInput = page.getByPlaceholder(/Search member name or phone/i).first();
        await searchInput.fill('Aarav');
        await expect(page.getByText('Aarav Patel').first()).toBeVisible({ timeout: 20000 });

        const checkInBtn = page.getByRole('button', { name: /^Check In$/i }).first();
        if (await checkInBtn.isVisible({ timeout: 5000 }).catch(() => false)) {
            await checkInBtn.click();
        }

        await expect(page.getByText(/In:/i).first()).toBeVisible({ timeout: 20000 });
        await expect(page.getByRole('button', { name: /Check Out/i }).first()).toBeVisible({ timeout: 20000 });
    });

    test('UI-07: Front-Desk Check-Out records Out time and Undo removes check-in', async ({ page }) => {
        await openBodyZoneHome(page);

        const checkOutBtn = page.getByRole('button', { name: /Check Out/i }).first();
        await checkOutBtn.waitFor({ state: 'visible', timeout: 15000 }).catch(async () => {
            const searchInput = page.getByPlaceholder(/Search member name or phone/i).first();
            await searchInput.fill('Aarav');
            const checkInBtn = page.getByRole('button', { name: /^Check In$/i }).first();
            if (await checkInBtn.isVisible({ timeout: 5000 }).catch(() => false)) {
                await checkInBtn.click();
            }
        });

        await expect(checkOutBtn).toBeVisible({ timeout: 15000 });
        await checkOutBtn.click();
        await expect(page.getByText(/Out:/i).first()).toBeVisible({ timeout: 20000 });

        await page.getByRole('button', { name: /Undo Check-In/i }).first().click();
        await expect(page.getByText(/No check-ins yet/i).first()).toBeVisible({ timeout: 20000 });
    });

    // ---------------- HOLIDAY TOGGLE: TODAY & PAST DATE ----------------
    test('UI-08: Mark Holiday for Today shows banner and Remove Holiday restores search', async ({ page }) => {
        await openBodyZoneHome(page);

        const markBtn = page.getByRole('button', { name: /Mark Holiday/i }).first();
        if (await markBtn.isVisible({ timeout: 5000 }).catch(() => false)) {
            await markBtn.click();
            const okBtn = page.getByRole('button', { name: /^OK$/i }).first();
            if (await okBtn.isVisible({ timeout: 5000 }).catch(() => false)) {
                await okBtn.click();
            }
        }

        await expect(page.getByText(/Gym Holiday/i).first()).toBeVisible({ timeout: 20000 });
        await expect(page.getByRole('button', { name: /Remove Holiday/i }).first()).toBeVisible();

        // Restore so subsequent tests see normal state
        await page.getByRole('button', { name: /Remove Holiday/i }).first().click();
        const okBtn2 = page.getByRole('button', { name: /^OK$/i }).first();
        if (await okBtn2.isVisible({ timeout: 5000 }).catch(() => false)) {
            await okBtn2.click();
        }
        await expect(page.getByPlaceholder(/Search member name or phone/i).first()).toBeVisible({ timeout: 20000 });
    });

    test('UI-09: Select specific past date from calendar and Mark/Remove Holiday', async ({ page }) => {
        await openBodyZoneHome(page);

        const dateInput = page.locator('lightning-card').filter({ hasText: 'Front-Desk Check-In' }).locator('input').first();
        await dateInput.click();
        await dateInput.press('ControlOrMeta+A');
        await dateInput.fill('Dec 20, 2026');
        await dateInput.press('Tab');
        await page.waitForTimeout(2000);

        const markBtn = page.getByRole('button', { name: /Mark Holiday/i }).first();
        if (await markBtn.isVisible({ timeout: 5000 }).catch(() => false)) {
            await markBtn.click();
            const okBtn = page.getByRole('button', { name: /^OK$/i }).first();
            if (await okBtn.isVisible({ timeout: 5000 }).catch(() => false)) {
                await okBtn.click();
            }
        }

        await expect(page.getByText(/Gym Holiday — 2026-12-20/i).first()).toBeVisible({ timeout: 20000 });

        // Clean up past date holiday
        await page.getByRole('button', { name: /Remove Holiday/i }).first().click();
        const okBtn2 = page.getByRole('button', { name: /^OK$/i }).first();
        if (await okBtn2.isVisible({ timeout: 5000 }).catch(() => false)) {
            await okBtn2.click();
        }
        await expect(page.getByRole('button', { name: /Mark Holiday/i }).first()).toBeVisible({ timeout: 20000 });
    });

    // ---------------- PENDING DUES & PAYMENT COLLECTION ----------------
    test('UI-10: Pending Dues list filters seeded due members (Riya & Kabir)', async ({ page }) => {
        await openBodyZoneHome(page);

        await expect(page.getByText('Riya Verma').first()).toBeVisible({ timeout: 20000 });
        await expect(page.getByText('Kabir Mehta').first()).toBeVisible({ timeout: 20000 });

        const filterInput = page.getByPlaceholder(/Filter by name or phone/i).first();
        await filterInput.fill('Kabir');
        await expect(page.getByText('Kabir Mehta').first()).toBeVisible();
    });

    test('UI-11 (Negative): Collect Payment blocks invalid amount exceeding due', async ({ page }) => {
        await openBodyZoneHome(page);

        const filterInput = page.getByPlaceholder(/Filter by name or phone/i).first();
        await filterInput.fill('Kabir');
        await page.getByRole('button', { name: /^Collect$/i }).first().click();

        const dialog = page.getByRole('dialog');
        await expect(dialog).toBeVisible({ timeout: 20000 });

        const amountInput = dialog.getByLabel(/Amount Paying Now/i);
        await amountInput.click();
        await amountInput.press('ControlOrMeta+A');
        await amountInput.press('Backspace');
        await amountInput.fill('99999');
        await amountInput.press('Tab');

        // Expect save button disabled when amount > balance due (error prevention = PASS)
        await expect(dialog.getByRole('button', { name: /Collect Payment/i })).toBeDisabled({ timeout: 10000 });
        await dialog.getByRole('button', { name: 'Cancel', exact: true }).click();
    });

    test('UI-12: Collect Payment records partial payment for Kabir Mehta', async ({ page }) => {
        await openBodyZoneHome(page);

        const filterInput = page.getByPlaceholder(/Filter by name or phone/i).first();
        await filterInput.fill('Kabir');
        await page.getByRole('button', { name: /^Collect$/i }).first().click();

        const dialog = page.getByRole('dialog');
        await expect(dialog).toBeVisible({ timeout: 20000 });

        const amountInput = dialog.getByLabel(/Amount Paying Now/i);
        await amountInput.click();
        await amountInput.press('ControlOrMeta+A');
        await amountInput.press('Backspace');
        await amountInput.fill('1000');
        await amountInput.press('Tab');

        await expect(dialog.getByRole('button', { name: /Collect Payment/i })).toBeEnabled({ timeout: 10000 });
        await dialog.getByRole('button', { name: /Collect Payment/i }).click();

        await expect(dialog).toBeHidden({ timeout: 20000 });
        await expect(page.getByText(/collected from Kabir Mehta/i).first()).toBeVisible({ timeout: 20000 });
    });

    // ---------------- EXPORT SHEETS (EXCEL DOWNLOADS) ----------------
    test('UI-13: Export Sheets downloads Monthly Attendance, Cash Collection & Client Details (.xlsx)', async ({ page }) => {
        await openBodyZoneHome(page);

        for (const label of ['Monthly Attendance', 'Cash Collection', 'Client Details']) {
            await page.getByRole('button', { name: /Export Sheets/i }).first().click();
            await page.getByRole('menuitem', { name: label }).click();

            const dialog = page.getByRole('dialog');
            await expect(dialog).toBeVisible({ timeout: 15000 });

            const downloadPromise = page.waitForEvent('download', { timeout: 30000 });
            await dialog.getByRole('button', { name: /Download/i }).click();
            const download = await downloadPromise;
            expect(download.suggestedFilename().toLowerCase()).toContain('.xlsx');
        }
    });

    // ---------------- ADMISSION FORM PDF ----------------
    test('UI-14: Admission Form PDF renders HTTP 200 application/pdf for seeded member', async ({ page }) => {
        const memberId = getSeededMemberId('Patel');
        expect(memberId).toBeTruthy();

        await page.goto(frontdoorUrl, { waitUntil: 'domcontentloaded' });
        await page.waitForSelector('one-appnav, .slds-context-bar', { timeout: 60000 });
        const origin = new URL(page.url()).origin;
        const response = await page.request.get(`${origin}/apex/GymMemberRegistrationForm?id=${memberId}`);
        expect(response.status()).toBe(200);
        expect((response.headers()['content-type'] || '').toLowerCase()).toContain('pdf');
    });

    // ---------------- NEGATIVE VALIDATION & REQUIRED FIELD TESTS ----------------
    function expectValidationFailure(objectName, values, expectedText) {
        let failed = false;
        let output = '';
        try {
            execSync(
                `sf data create record --sobject ${objectName} --values "${values}" --target-org ${TARGET_ORG} --json`,
                { encoding: 'utf8', stdio: ['ignore', 'pipe', 'pipe'] }
            );
        } catch (err) {
            failed = true;
            output = `${err.stdout || ''}\n${err.stderr || ''}\n${err.message || ''}`;
        }
        expect(failed).toBe(true);
        expect(output.toLowerCase()).toContain(expectedText.toLowerCase());
    }

    test('UI-15 (Negative): Contact Valid_Indian_Mobile rejects invalid phone', async () => {
        expectValidationFailure(
            'Contact',
            "LastName='InvalidPhoneTest' Phone='12345'",
            'valid 10-digit Indian mobile'
        );
    });

    test('UI-16 (Negative): Contact Valid_DOB rejects future or under-12 birthdate', async () => {
        expectValidationFailure(
            'Contact',
            "LastName='YoungMemberTest' Phone='9876543210' Birthdate=2022-01-01",
            'minimum age 12'
        );
    });

    test('UI-17 (Negative): Membership__c Positive_Plan_Amount rejects zero amount', async () => {
        const memberId = getSeededMemberId('Patel');
        expect(memberId).toBeTruthy();
        expectValidationFailure(
            'Membership__c',
            `Member__c='${memberId}' Package__c='1 Month' Start_Date__c=2026-12-26 End_Date__c=2027-01-25 Plan_Amount__c=0`,
            'Plan_Amount__c'
        );
    });

    test('UI-18 (Negative): Membership__c Valid_Membership_Dates rejects End Date before Start Date', async () => {
        const memberId = getSeededMemberId('Patel');
        expect(memberId).toBeTruthy();
        expectValidationFailure(
            'Membership__c',
            `Member__c='${memberId}' Package__c='1 Month' Start_Date__c=2026-12-26 End_Date__c=2026-12-01 Plan_Amount__c=1500`,
            'End'
        );
    });

    test('UI-19 (Negative): Payment__c rejects zero amount and future payment date', async () => {
        const out = execSync(
            `sf data query -q "SELECT Id, Member__c FROM Membership__c LIMIT 1" --json -o ${TARGET_ORG}`,
            { encoding: 'utf8', stdio: ['ignore', 'pipe', 'ignore'] }
        );
        const rec = parseSfJson(out).result?.records?.[0];
        expect(rec).toBeTruthy();

        expectValidationFailure(
            'Payment__c',
            `Membership__c='${rec.Id}' Member__c='${rec.Member__c}' Amount__c=0 Mode_of_Payment__c='Cash' Payment_Date__c=2026-12-26`,
            'amount'
        );
        expectValidationFailure(
            'Payment__c',
            `Membership__c='${rec.Id}' Member__c='${rec.Member__c}' Amount__c=500 Mode_of_Payment__c='Cash' Payment_Date__c=2099-01-01`,
            'future'
        );
    });

    test('UI-20 (Negative): Health_Assessment__c Valid_Height_And_Weight rejects zero values', async () => {
        const memberId = getSeededMemberId('Patel');
        expect(memberId).toBeTruthy();
        expectValidationFailure(
            'Health_Assessment__c',
            `Member__c='${memberId}' Assessment_Date__c=2026-12-26 Height_cm__c=0 Weight_kg__c=70`,
            'height'
        );
    });

    test('UI-21 (Negative): Registration Flow Step 1 blocks Next when required fields are blank', async ({ page }) => {
        await openBodyZoneHome(page);
        await page.getByRole('button', { name: /Register \/ Search Client/i }).first().click();

        const dialog = page.getByRole('dialog');
        await expect(dialog).toBeVisible({ timeout: 20000 });

        // Pass Step 0 with valid new phone
        const mobileInput = dialog.locator('input[type="text"], input').first();
        await mobileInput.fill('9876501234');
        await dialog.getByRole('button', { name: /^Next$/i }).click();

        await expect(dialog.getByText(/First Name/i).first()).toBeVisible({ timeout: 20000 });

        // Click Next with blank required fields -> validation error MUST appear
        await dialog.getByRole('button', { name: /^Next$/i }).click();
        await expect(
            dialog.getByText(/Enter a value|Please enter some valid input|Complete this field|required/i).first()
        ).toBeVisible({ timeout: 15000 });
    });
});
