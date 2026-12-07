/**
 * ――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――
 * Class Name      : SFS_WorkOrderController
 * Author          : Priyanshi Patidar
 * Created Date    : Aug 19, 2026
 * Last Modified By: Priyanshi Patidar
 * Last Modified On: Aug 19, 2026
 * Description     : This class creats related records for WOLI, Service Appointments, TimeSheet, TimeSheet Entries
 * ――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――
 */

public class SFS_WorkOrderController {
    public static void createRelatedRecords(WorkOrder wo) {
        try {
            Decimal travelHours = wo.SFS_Travel_Hours__c != null ? wo.SFS_Travel_Hours__c : 0;
            Decimal laborHours = wo.SFS_Labor_Hours__c != null ? wo.SFS_Labor_Hours__c : 0;
            Integer totalMinutes = Integer.valueOf(Math.round((travelHours + laborHours) * 60));
            Integer travelMinutes = Integer.valueOf(Math.round(travelHours * 60));
            Integer laborMinutes = Integer.valueOf(Math.round(laborHours * 60));

            DateTime startDate = wo.SFS_Actual_Resolution_Date__c.addMinutes(-totalMinutes);
            DateTime travelStart = startDate;
            DateTime travelEnd = startDate.addMinutes(travelMinutes);
            DateTime laborStart = travelEnd;
            DateTime laborEnd = laborStart.addMinutes(laborMinutes);

            Schema.Location loc = getLocation(wo.LocationId);

            List<WorkOrderLineItem> wolis = createWorkOrderLineItems( wo, loc, travelStart, travelEnd, laborStart, laborEnd);

            ServiceAppointment sa = createServiceAppointment( wo, loc, startDate );

            ServiceResource sr = getServiceResource();

            createAssignedResource(sa.Id, sr.Id);

            Timesheet ts = createTimesheet( sr.Id, startDate.date(), wo.SFS_Actual_Resolution_Date__c.date());

            createTimesheetEntries( ts.Id, wo, loc, wolis);
            
            //Update the WO Status to Closed
            WorkOrder workOrder=[Select Id, Status from WorkOrder where id=:wo.Id];
            workOrder.Status = 'Closed';
            update workOrder;
                
   
        } 
        catch (Exception e) {
            logError('Unhandled exception in SFS_WorkOrderController createRelatedRecords method ',e);
            throw e;
        }
    }

    public static Schema.Location getLocation(Id locationId) {
        return [ SELECT Id, VisitorAddressId, VisitorAddress.Street, VisitorAddress.City, VisitorAddress.State, VisitorAddress.PostalCode, 
                VisitorAddress.Country, TimeZone FROM Location WHERE Id = :locationId LIMIT 1 ];
    }

    public static List<WorkOrderLineItem> createWorkOrderLineItems( WorkOrder wo, Schema.Location loc, Datetime travelStart, Datetime travelEnd, Datetime laborStart, Datetime laborEnd) {
        Id usageRecordTypeId = Schema.SObjectType.WorkOrderLineItem.getRecordTypeInfosByName().get('Usage/Consumption').getRecordTypeId();

        WorkType wt = [SELECT Id, EstimatedDuration FROM WorkType WHERE Name = 'Customer Relationship' LIMIT 1];

        Id laborProductId, travelProductId;
        System.debug('Pricebook123'+wo.Pricebook2Id);

        for (PricebookEntry pbe : [SELECT Id, Name, UnitPrice, Product2.Name FROM PricebookEntry WHERE Pricebook2Id = :wo.Pricebook2Id AND IsActive = TRUE ]) {
            if (pbe.Name != null && pbe.Product2.Name =='Labor Hours') {
                laborProductId = pbe.Id;
            }

            if (pbe.Name != null && pbe.Product2.Name =='Travel Hours') {
                travelProductId = pbe.Id;
            }
        }

        List<WorkOrderLineItem> wolis = new List<WorkOrderLineItem>();

        wolis.add(
            new WorkOrderLineItem(
                WorkOrderId = wo.Id,
                SFS_Line_Type__c = 'Labor',
                WorkTypeId = wt.Id,
                PricebookEntryId = laborProductId,
                RecordTypeId = usageRecordTypeId,
                Status = 'Completed',
                Description = wo.SFS_Comment__c,
                StartDate = laborStart,
                EndDate = laborEnd,
                LocationId = loc.Id,
                Quantity = wo.SFS_Labor_Hours__c,
                SFS_Line_Price_Per_Unit__c=0,
                SFS_Total_Line_Price__c=0,
                Discount = 0
            )
        );

        wolis.add(
            new WorkOrderLineItem(
                WorkOrderId = wo.Id,
                SFS_Line_Type__c = 'Travel',
                WorkTypeId = wt.Id,
                PricebookEntryId = travelProductId,
                RecordTypeId = usageRecordTypeId,
                Status = 'Completed',
                Description = wo.SFS_Comment__c,
                StartDate = travelStart,
                EndDate = travelEnd,
                LocationId = loc.Id,
                Quantity = wo.SFS_Travel_Hours__c,
                SFS_Line_Price_Per_Unit__c=0,
                SFS_Total_Line_Price__c=0,
                Discount = 0
            )
        );
        try {
            insert wolis;
            System.debug('Inserted WOLI: '+wolis);
        } 
        catch (Exception exc) {
            try {
                logError('Error occurred while creating WOLI', exc);
            } 
            catch (Exception logEx) {
                System.debug('Failed to create error log: ' + logEx.getMessage());
            }
            throw exc;
        }
        return wolis;
    }

    public static ServiceAppointment createServiceAppointment( WorkOrder wo, Schema.Location loc, Datetime startDate ){
        WorkType wt = [SELECT Id, EstimatedDuration FROM WorkType WHERE Name = 'Customer Relationship' LIMIT 1];
        Decimal totalMinutes = 0;
        if (wo.SFS_Labor_Hours__c != null) totalMinutes += Math.round(wo.SFS_Labor_Hours__c * 60);
        if (wo.SFS_Travel_Hours__c != null) totalMinutes += Math.round(wo.SFS_Travel_Hours__c * 60);

        ServiceAppointment sa = new ServiceAppointment(
            ParentRecordId = wo.Id,
            Subject = wo.Subject,
            Description = wo.Description,
            ServiceTerritoryId = wo.ServiceTerritoryId,
            Status = 'Completed',
            ServiceNote = wo.SFS_Comment__c,
            EarliestStartTime = System.now(),
            DueDate = System.now() + 1 ,
            SchedStartTime = startDate,
            SchedEndTime = wo.SFS_Actual_Resolution_Date__c,
            ActualStartTime=System.now(),
            ActualEndTime=System.now().addMinutes(Integer.valueOf(totalMinutes))
        );

        if (loc.VisitorAddressId != null) {
            sa.Street = loc.VisitorAddress.Street;
            sa.City = loc.VisitorAddress.City;
            sa.State = loc.VisitorAddress.State;
            sa.PostalCode = loc.VisitorAddress.PostalCode;
            sa.Country = loc.VisitorAddress.Country;
        }

        try {
            insert sa;
            System.debug('Inserted Service Appointments: '+sa);
        } 
        catch (Exception exc) {
            try {
                logError(
                    'Error occurred while creating Service Appointment', exc);
            } 
            catch (Exception logEx) {
                System.debug(
                    'Failed to create error log: ' + logEx.getMessage());
            }
            throw exc;
        }
        return sa;
    }

    public static ServiceResource getServiceResource() {
        return [ SELECT Id FROM ServiceResource WHERE RelatedRecordId = :UserInfo.getUserId() AND ResourceType='T' AND IsActive = TRUE LIMIT 1 ];
    }

    public static void createAssignedResource(Id serviceAppointmentId, Id serviceResourceId) {
        AssignedResource ar = new AssignedResource();
        ar.ServiceAppointmentId = serviceAppointmentId;
        ar.ServiceResourceId = serviceResourceId;
        try {
            insert ar;
            System.debug('Inserted Assigned Resource: '+ar);
        } 
        catch (Exception exc) {
            try {
                logError('Error occurred while creating Assigned resource', exc);
            } catch (Exception logEx) {
                System.debug('Failed to create error log: ' + logEx.getMessage());
            }
            throw exc;
        }
    }

    public static Timesheet createTimesheet(Id serviceResourceId, Date startDate, Date endDate) {
        List<Timesheet> sheets = [ SELECT Id FROM Timesheet WHERE ServiceResourceId = :serviceResourceId AND StartDate = :startDate AND EndDate = :endDate LIMIT 1];

        if (!sheets.isEmpty()) {
            return sheets[0];
        }

        Timesheet ts = new Timesheet( ServiceResourceId = serviceResourceId, StartDate = startDate, EndDate = endDate, Status = 'Approved' );
        
        try {
            insert ts;
            System.debug('Inserted Time sheet: '+ts);
        } 
        catch (Exception exc) {
            try {
                logError('Error occurred while creating Time Sheet', exc);
            } catch (Exception logEx) {
                System.debug('Failed to create error log: ' + logEx.getMessage());
            }
            throw exc;
        }
        return ts;
    }

    public static void createTimesheetEntries( Id timesheetId, WorkOrder wo, Schema.Location loc, List<WorkOrderLineItem> wolis){
        List<TimeSheetEntry> entries = new List<TimeSheetEntry>();

        entries.add(
            new TimeSheetEntry(
                TimeSheetId = timesheetId,
                WorkOrderId = wo.Id,
                WorkOrderLineItemId = wolis[0].Id,
                StartTime = wolis[0].StartDate,
                EndTime = wolis[0].EndDate,
                Subject = wo.Subject,
                Status = 'Submitted',
                Type = 'Direct',           
                Description = wo.Description,
                LocationTimeZone = loc.TimeZone
            )
        );

        entries.add(
            new TimeSheetEntry(
                TimeSheetId = timesheetId,
                WorkOrderId = wo.Id,
                WorkOrderLineItemId = wolis[1].Id,
                StartTime = wolis[1].StartDate,
                EndTime = wolis[1].EndDate,
                Subject = wo.Subject,
                Status = 'Submitted',
                Type = 'Direct',
                Description = wo.Description,
                LocationTimeZone = loc.TimeZone
            )
        );

        try {
            insert entries;
            System.debug('Inserted Time Sheet Entries: '+entries);
        } 
        catch (Exception exc) {
            try {
                logError('Error occurred while creating Time Sheet', exc);
            } catch (Exception logEx) {
                System.debug('Failed to create error log: ' + logEx.getMessage());
            }
            throw exc;
        }
    }

    public static void logError(String errMessage, Exception e) {
        
        String stackTrace = e.getStackTraceString();
        Integer lineNumber = e.getLineNumber();

        String fullMessage ='EXCEPTION TYPE: ' + e.getTypeName() + '\n' +
            'EXCEPTION MESSAGE: ' + e.getMessage() + '\n' +
            'LINE NUMBER: ' + String.valueOf(lineNumber) + '\n' +
            'STACK TRACE: \n' + stackTrace;

        if(fullMessage.length() > 130000) {
            fullMessage = fullMessage.substring(0, 130000);
        }
        SVC_ErrorLog__c errorLog = new SVC_ErrorLog__c();
        errorLog.Description__c = fullMessage;
        errorLog.Exception__c = 'Apex class: SFS_WorkOrderController: '+errMessage;
        errorLog.Type__c = 'Error';
        insert errorLog;
    }
}