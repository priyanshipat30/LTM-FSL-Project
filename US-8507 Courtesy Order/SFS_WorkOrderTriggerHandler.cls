/*
 * Class Name      : SFS_WorkOrderTriggerHandler
 * Author          : Priyanshi Patidar
 * Created Date    : 10-08-2026
 * Last Modified By: Priyanshi Patidar
 * Last Modified On: 12-08-2026
 * Modification Logs:
 * Date         Developer     Change
 * 12/11/26     Priyanshi     Updating WO closing logic for SAP and Games WO
 */
public class SFS_WorkOrderTriggerHandler {

    public static void handleAfterUpdate(List<WorkOrder> newWorkOrderList, Map<Id, WorkOrder> oldWorkOrderMap) {
        if (newWorkOrderList == null || newWorkOrderList.isEmpty() || oldWorkOrderMap == null || oldWorkOrderMap.isEmpty()) {
            return;
        }

        // Call Helper to initiate Integration
        SFS_WorkOrder_IntegrationHelper.handleSAPOutboundIntegration(newWorkOrderList, oldWorkOrderMap);
    }

    public static void handleBeforeInsert(List<WorkOrder> newWorkOrderList) {
    }

    public static void handleAfterInsert(List<WorkOrder> newWorkOrderList) {
        if (newWorkOrderList == null || newWorkOrderList.isEmpty()) {
            return;
        }

        for (WorkOrder wo : newWorkOrderList) {
            if (!wo.From_Action_Launcher__c) {
                continue;
            }
            SFS_WorkOrderController.createRelatedRecords(wo);            
        }
    }

    public static void handleBeforeUpdate(List<WorkOrder> newList, Map<Id, WorkOrder> oldMap) {
        if (newList == null || newList.isEmpty() || oldMap == null || oldMap.isEmpty()) {
            return;
        }

        Set<Id> workOrderIds = new Set<Id>();

        for (WorkOrder wo : newList) {
            WorkOrder oldWo = oldMap.get(wo.Id);
            if (wo.Status == 'Closed' || wo.Status == 'Completed') {
                workOrderIds.add(wo.Id);
            }
        }

        if (workOrderIds.isEmpty()) {
            return;
        }

        // Need ERP Source + Record Type + WO Type to decide if Mileage is exempt
        Map<Id, WorkOrder> woInfoMap = new Map<Id, WorkOrder>([
            SELECT Id, SFS_ERP_Source__c, SFS_Work_Order_Type__c, RecordType.DeveloperName
            FROM WorkOrder
            WHERE Id IN :workOrderIds
        ]);

        Set<Id> invalidWorkOrders = new Set<Id>();

        for (WorkOrderLineItem woli : [
            SELECT Id, WorkOrderId, Status, SFS_Line_Type__c
            FROM WorkOrderLineItem
            WHERE WorkOrderId IN :workOrderIds
            AND Status != 'Completed'
        ]) {
            WorkOrder workOrder = woInfoMap.get(woli.WorkOrderId);
            if (workOrder == null) {
                invalidWorkOrders.add(woli.WorkOrderId);
                continue;
            }

            // For SAP --> Mileage is not mandatory
            if (isMileageExempt(workOrder, woli)) {
                continue;
            }

            invalidWorkOrders.add(woli.WorkOrderId);
        }

        // Block closure, except Cycle Count
        for (WorkOrder wo : newList) {
            if (!invalidWorkOrders.contains(wo.Id)) {
                continue;
            }
            WorkOrder woInfo = woInfoMap.get(wo.Id);
            String woType = woInfo != null ? woInfo.SFS_Work_Order_Type__c : wo.SFS_Work_Order_Type__c;
            if (woType != 'Cycle Count') {
                wo.addError('Work Order can be Closed/Completed only when all Work Order Line Items are Completed.');
            }
        }
    }

    private static Boolean isMileageExempt(WorkOrder wo, WorkOrderLineItem woli) {
        if (wo == null || woli == null) {
            return false;
        }
        if (woli.SFS_Line_Type__c != 'Mileage') {
            return false;
        }

        // Only 【entity-SAP¦canonical_name=SAP】 is exempt - Business Central will return false here
        String erp = wo.SFS_ERP_Source__c != null ? wo.SFS_ERP_Source__c.trim() : null;
        if (!'SAP'.equalsIgnoreCase(erp)) {
            return false;
        }

        String rt = wo.RecordType != null ? wo.RecordType.DeveloperName : null;
        if ('Repair'.equalsIgnoreCase(rt) || 'SFS_Scheduled_Events'.equalsIgnoreCase(rt)) {
            return true;
        }
        return false;
    }
}