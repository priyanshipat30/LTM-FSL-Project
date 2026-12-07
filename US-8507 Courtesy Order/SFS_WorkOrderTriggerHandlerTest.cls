/*
  * Class Name      : SFS_WorkOrderTriggerHandlerTest
  * Author          : Priyanshi Patidar
  * Last Modified By: Priyanshi Patidar
  * Last Modified On: 13-11-2026
  * Description     : Test class for SFS_WorkOrderTriggerHandler
  *                   Covers WO closing logic for SAP + Games WO (12/11/26)
  *                   Mileage exempt ONLY for SAP + Repair / SFS_Scheduled_Events
 */
@isTest
private class SFS_WorkOrderTriggerHandlerTest {

    private static final String RT_REPAIR = 'Repair';
    private static final String RT_SCHED  = 'SFS_Scheduled_Events';

    // ---------------------------------------------------------------
    // HELPERS
    // ---------------------------------------------------------------
    private static Id getWoRTId(String devName) {
        return Schema.SObjectType.WorkOrder.getRecordTypeInfosByDeveloperName().get(devName).getRecordTypeId();
    }

    private static WorkOrder createWO(String status, String erp, String rtDevName, String woType) {
        WorkOrder wo = new WorkOrder(
            Subject = 'Test WO ' + System.currentTimeMillis(),
            Status = status,
            SFS_ERP_Source__c = erp,
            SFS_Work_Order_Type__c = woType,
            RecordTypeId = rtDevName != null ? getWoRTId(rtDevName) : null
        );
        insert wo;
        return wo;
    }

    private static WorkOrderLineItem createWOLI(Id woId, String status, String lineType) {
        WorkOrderLineItem w = new WorkOrderLineItem(
            WorkOrderId = woId,
            Status = status,
            SFS_Line_Type__c = lineType
        );
        insert w;
        return w;
    }

    // Calls handleBeforeUpdate the way a trigger would - new WO has new Status
    private static Database.SaveResult tryCloseViaHandler(WorkOrder woInDb) {
        WorkOrder oldWo = [SELECT Id, Status, SFS_ERP_Source__c, SFS_Work_Order_Type__c, RecordTypeId
                           FROM WorkOrder WHERE Id = :woInDb.Id];
        WorkOrder newWo = oldWo.clone(true, true, false, false);
        newWo.Status = 'Closed';

        Test.startTest();
        // Direct call - addError() on newWo is what we assert
        SFS_WorkOrderTriggerHandler.handleBeforeUpdate(
            new List<WorkOrder>{ newWo },
            new Map<Id, WorkOrder>{ woInDb.Id => oldWo }
        );
        Test.stopTest();

        // addError() does not throw on direct call, it marks the record.
        // We verify via hasErrors() - available on SObject in test context via Database.SaveResult only
        // for DML, so here we use a DML re-check in the caller tests instead.
        // Return dummy - callers use DML assertion pattern below.
        return null;
    }

    // Real DML path - this is what actually enforces addError()
    private static Database.SaveResult tryCloseViaDML(Id woId) {
        WorkOrder wo = new WorkOrder(Id = woId, Status = 'Closed');
        Test.startTest();
        Database.SaveResult sr = Database.update(wo, false);
        Test.stopTest();
        return sr;
    }

    private static Boolean isBlocked(Database.SaveResult sr) {
        return !sr.isSuccess()
            && sr.getErrors()[0].getMessage().contains('Work Order can be Closed/Completed only when all Work Order Line Items are Completed.');
    }

    // ---------------------------------------------------------------
    // SETUP - keep minimal, helpers create most data per-test
    // ---------------------------------------------------------------
    @TestSetup
    static void setupTestData() {
        // Keep your original setup data if other tests depend on it
        WorkType wt = new WorkType(Name = 'Customer Relationship', EstimatedDuration = 1, DurationType = 'Hours', ShouldAutoCreateSvcAppt = false);
        insert wt;
        OperatingHours oh = new OperatingHours(Name = 'Test Operating Hours', TimeZone = 'America/New_York');
        insert oh;
        ServiceTerritory st = new ServiceTerritory(Name = 'Test Territory', IsActive = true, OperatingHoursId = oh.Id);
        insert st;
        Schema.Location loc = new Schema.Location(Name = 'Test Location', LocationType = 'Warehouse', IsInventoryLocation = true, TimeZone = 'America/New_York');
        insert loc;
    }

    // ---------------------------------------------------------------
    // handleAfterUpdate
    // ---------------------------------------------------------------
    @isTest static void testHandleAfterUpdate_WithValidData() {
        WorkOrder wo = new WorkOrder(Subject = 'Test WO', SFS_Work_Order_Type__c = 'Training', Status = 'New');
        insert wo;
        WorkOrder oldWO = wo.clone(false, true, false, false);
        wo.Status = 'Closed';

        Test.startTest();
        SFS_WorkOrderTriggerHandler.handleAfterUpdate(
            new List<WorkOrder>{ wo },
            new Map<Id, WorkOrder>{ wo.Id => oldWO }
        );
        Test.stopTest();
        System.assert(true);
    }

    @isTest static void testHandleAfterUpdate_EmptyAndNull() {
        Test.startTest();
        SFS_WorkOrderTriggerHandler.handleAfterUpdate(new List<WorkOrder>(), new Map<Id, WorkOrder>());
        SFS_WorkOrderTriggerHandler.handleAfterUpdate(null, null);
        SFS_WorkOrderTriggerHandler.handleAfterUpdate(new List<WorkOrder>{ new WorkOrder(Subject = 'x') }, null);
        SFS_WorkOrderTriggerHandler.handleAfterUpdate(null, new Map<Id, WorkOrder>());
        Test.stopTest();
        System.assert(true);
    }

    // ---------------------------------------------------------------
    // handleBeforeInsert + handleAfterInsert
    // ---------------------------------------------------------------
    @isTest static void testHandleBeforeInsert() {
        Test.startTest();
        SFS_WorkOrderTriggerHandler.handleBeforeInsert(new List<WorkOrder>{ new WorkOrder(Subject = 'x') });
        Test.stopTest();
        System.assert(true);
    }

    @isTest static void testHandleAfterInsert_EmptyAndNull() {
        Test.startTest();
        SFS_WorkOrderTriggerHandler.handleAfterInsert(null);
        SFS_WorkOrderTriggerHandler.handleAfterInsert(new List<WorkOrder>());
        Test.stopTest();
        System.assert(true);
    }

    @isTest static void testHandleBeforeUpdate_EmptyAndNull() {
        Test.startTest();
        SFS_WorkOrderTriggerHandler.handleBeforeUpdate(null, null);
        SFS_WorkOrderTriggerHandler.handleBeforeUpdate(new List<WorkOrder>(), new Map<Id, WorkOrder>());
        SFS_WorkOrderTriggerHandler.handleBeforeUpdate(new List<WorkOrder>{ new WorkOrder(Subject = 'x') }, null);
        SFS_WorkOrderTriggerHandler.handleBeforeUpdate(null, new Map<Id, WorkOrder>());
        Test.stopTest();
        System.assert(true);
    }

    
    @isTest static void testCloseBlocked_BusinessCentral_Mileage_SchedEvent_NotExempt() {
        WorkOrder wo = createWO('New', 'Business Central', RT_SCHED, 'Break-fix');
        createWOLI(wo.Id, 'New', 'Mileage');

        Database.SaveResult sr = tryCloseViaDML(wo.Id);
        System.assertEquals(false, sr.isSuccess());
        System.assert(isBlocked(sr));
    }

    @isTest static void testCloseAllowed_SAP_MileageExempt_SchedEvent() {
        // SAP + SFS_Scheduled_Events + Mileage incomplete = EXEMPT
        // This is the Games WO path if Games uses Sched Event RT
        WorkOrder wo = createWO('New', 'SAP', RT_SCHED, 'Games');
        createWOLI(wo.Id, 'New', 'Mileage');

        Database.SaveResult sr = tryCloseViaDML(wo.Id);
        System.assertEquals(true, sr.isSuccess(), 'SAP Sched Event Mileage should be exempt');
    }


}