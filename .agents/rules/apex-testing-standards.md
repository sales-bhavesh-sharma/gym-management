---
trigger: glob
globs:
  - "**/*.cls"
description: Strict Salesforce Apex unit testing standards, TestDataFactory usage, and 95% minimum code coverage enforcement.
---

# Apex Unit Testing Standards

All Salesforce Apex test classes in this project must strictly adhere to the following standards.

## 1. Structure & Isolation
- **Class Signature:** Every test class must be `@IsTest private class <ClassName>Test`.
- **No Production Data / Hardcoded IDs:** Strictly NO `SeeAllData=true` and NO hardcoded Salesforce Record IDs.
- **Centralized Factory:** Centralize all test data creation in a reusable `@IsTest public class TestDataFactory` with bulk-friendly methods supporting `Boolean doInsert`.
- **Shared Baseline Setup:** Use `@TestSetup static void setupData()` to create shared baseline records once per test class.

## 2. Execution & Security
- **Governor Limit Isolation:** Wrap the unit under test in `Test.startTest()` and `Test.stopTest()` in every test method to reset governor limits and execute asynchronous jobs synchronously.
- **Security & Sharing Context:** Use `System.runAs(testUser)` wherever user-mode queries (`WITH USER_MODE`), `AccessLevel.USER_MODE` DML, sharing rules, or permission-set access are tested.

## 3. Modern Assertions Only
- **Use `Assert` Class:** Strictly use `System.Assert` methods (`Assert.areEqual`, `Assert.areNotEqual`, `Assert.isTrue`, `Assert.isFalse`, `Assert.isNull`, `Assert.isNotNull`, `Assert.fail`) with a descriptive failure message on every assertion.
- **No Legacy Assertions:** Never use legacy `System.assert*` methods (`System.assert`, `System.assertEquals`, `System.assertNotEquals`).

## 4. Required Test Coverage & Scenarios
- **Scenario Completeness:** Every test class must include:
  - **Positive tests** (happy path)
  - **Negative tests** (using `Assert.fail('Expected exception...')` inside `try` and exception verification in `catch`)
  - **Bulk tests** (200 records for triggers, batches, and services)
  - **Edge / Boundary cases** (nulls, empty lists, boundary dates/values, legacy formats)
- **Naming Convention:** Follow descriptive naming: `methodName_expectedBehavior_whenCondition`.
- **Mocking:** Use `HttpCalloutMock` for HTTP callouts and dependency injection / `Test.isRunningTest()` mocking for Big Object (`__b`) operations.

## 5. Coverage Gate
- **Minimum 95% Coverage:** Every production Apex class and trigger must achieve at least **95% line coverage**, verified via `sf apex run test --test-level RunLocalTests --code-coverage --result-format human --wait 10` before completing any task.
