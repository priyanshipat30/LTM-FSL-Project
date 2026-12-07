trigger WorkOrderTrigger on WorkOrder (before insert, after insert, before update, after update, after delete) {
    SFS_Object_Setting__mdt workOrderSetting = SFS_Object_Setting__mdt.getInstance('WorkOrder');
    if(!workOrderSetting.Run_Triggers__c){
        return;
    }
    if (Trigger.isAfter && Trigger.isUpdate) {
        SFS_WorkOrderTriggerHandler.handleAfterUpdate(Trigger.new,Trigger.oldMap);
    }

    if (Trigger.isAfter && Trigger.isInsert) {
        SFS_WorkOrderTriggerHandler.handleAfterInsert(Trigger.new);
    }
     if (Trigger.isBefore && Trigger.isUpdate) {
        SFS_WorkOrderTriggerHandler.handleBeforeUpdate(Trigger.new,Trigger.oldMap);
    }
}