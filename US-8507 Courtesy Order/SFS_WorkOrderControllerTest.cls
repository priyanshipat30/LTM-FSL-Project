/**
 * ――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――
 * Class Name      : SFS_WorkOrderControllerTest
 * Author          : Priyanshi Patidar
 * Created Date    : Aug 20, 2026
 * Last Modified By: Priyanshi Patidar
 * Last Modified On: Aug 20, 2026
 * Description     : Test class for SFS_WorkOrderController.
 *                   Covers: WOLI creation, ServiceAppointment, AssignedResource,
 *                   Timesheet, TimesheetEntry creation, Timesheet reuse, and
 *                   DML exception error-logging via SVC_ErrorLog__c.
 * ――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――
 */
@IsTest(SeeAllData=false)
private class SFS_WorkOrderControllerTest {
    private static final Integer TRAVEL_HOURS = 2;
    private static final Integer LABOR_HOURS = 3;

    @TestSetup
    static void setupTestData() {
        WorkType wt = new WorkType( Name = 'Customer Relationship', EstimatedDuration = 1, DurationType = 'Hours', ShouldAutoCreateSvcAppt = false );
        insert wt;
        
        OperatingHours oh = new OperatingHours( Name = 'Test Operating Hours', TimeZone = 'America/New_York' );
        insert oh;
        
        ServiceTerritory st = new ServiceTerritory( Name = 'Test Territory', IsActive = true, OperatingHoursId = oh.Id );
        insert st;
        
        Schema.Location loc = new Schema.Location( Name = 'Test Location', LocationType = 'Warehouse', IsInventoryLocation = true, TimeZone = 'America/New_York' );
        insert loc;
        
        Schema.Address addr = new Schema.Address( Street = '123 Main Street', City = 'Boston', State = 'MA', PostalCode = '02101', Country = 'USA', LocationType = 'Site', ParentId = loc.Id );
        insert addr;
        
        loc.VisitorAddressId = addr.Id;
        update loc;
        
        Pricebook2 pb = new Pricebook2(Name = 'SFS Test Pricebook', IsActive = true);
        insert pb;
        
        Product2 laborProd = new Product2(Name = 'Labor Hours', IsActive = true);
        Product2 travelProd = new Product2(Name = 'Travel Hours', IsActive = true);
        insert new List<Product2>{ laborProd, travelProd };
            
        PricebookEntry stdLabor = new PricebookEntry(
            Pricebook2Id = Test.getStandardPricebookId(),
            Product2Id = laborProd.Id,
            UnitPrice = 100,
            IsActive = true
        );
        PricebookEntry stdTravel = new PricebookEntry(
            Pricebook2Id = Test.getStandardPricebookId(),
            Product2Id = travelProd.Id,
            UnitPrice = 50,
            IsActive = true
        );
        insert new List<PricebookEntry>{ stdLabor, stdTravel };
            
        PricebookEntry laborPbe = new PricebookEntry(Pricebook2Id = pb.Id, Product2Id = laborProd.Id, UnitPrice = 100, IsActive = true );
        PricebookEntry travelPbe = new PricebookEntry(Pricebook2Id = pb.Id, Product2Id = travelProd.Id, UnitPrice = 50, IsActive = true );
        insert new List<PricebookEntry>{ laborPbe, travelPbe };
            
        DateTime closedOn = DateTime.now();
        DateTime startDate = closedOn.addHours(-(TRAVEL_HOURS + LABOR_HOURS));

        WorkOrder wo = new WorkOrder(
            Subject = 'Test Work Order',
            Description = 'Test Description',
            Status = 'Completed',
            SFS_Work_Order_Type__c = 'Courtesy',
            LocationId = loc.Id,
            Pricebook2Id = pb.Id,
            ServiceTerritoryId = st.Id,
            SFS_Travel_Hours__c = TRAVEL_HOURS,
            SFS_Labor_Hours__c = LABOR_HOURS,
            SFS_Actual_Resolution_Date__c = closedOn,
            SFS_Comment__c = 'Test comment',
            StartDate = startDate,
            EndDate = closedOn,
            Duration=TRAVEL_HOURS+LABOR_HOURS
        );
        insert wo;
        
        ServiceResource sr = new ServiceResource( Name = 'Test Technician', RelatedRecordId = UserInfo.getUserId(), ResourceType = 'T', IsActive = true );
        insert sr;
        
        ServiceTerritoryMember stm = new ServiceTerritoryMember( ServiceTerritoryId = st.Id, ServiceResourceId = sr.Id, EffectiveStartDate = startDate.addDays(-1), TerritoryType = 'P' );
        insert stm;
    }

    public static WorkOrder getWorkOrder() {
        return [ SELECT Id, Subject, Description, Status, EndDate, StartDate, Pricebook2Id, Duration, LocationId, ServiceTerritoryId, SFS_Travel_Hours__c, 
                SFS_Labor_Hours__c, SFS_Actual_Resolution_Date__c, SFS_Comment__c FROM WorkOrder LIMIT 1 ];
    }
    
    //Test method SFS_WorkOrderController.getLocation
    @isTest
    public static void shouldReturnLocation() {
        WorkOrder wo = getWorkOrder();
        
        Test.startTest();
        Schema.Location loc = SFS_WorkOrderController.getLocation(wo.LocationId);
        Test.stopTest();
        
        Assert.areEqual(wo.LocationId, loc.Id);
        Assert.isNotNull(loc.TimeZone);
    }
	
    //Test method SFS_WorkOrderController.createWorkOrderLineItems
    @isTest
    static void shouldCreateWorkOrderLineItems() {
        WorkOrder wo = getWorkOrder();
        Schema.Location loc = [SELECT Id FROM Location LIMIT 1];
        Datetime laborStart = Datetime.now();
        Datetime laborEnd = laborStart.addHours(3);
        Datetime travelStart = laborStart.addHours(-2);
        Datetime travelEnd = laborStart;
        
        Test.startTest();
        List<WorkOrderLineItem> wolis = SFS_WorkOrderController.createWorkOrderLineItems( wo, loc, travelStart, travelEnd, laborStart, laborEnd);
        Test.stopTest();
        
        Assert.areEqual(2, wolis.size());
        List<WorkOrderLineItem> insertedWolis = [ SELECT Id, SFS_Line_Type__c FROM WorkOrderLineItem WHERE WorkOrderId = :wo.Id ];
        Assert.areEqual(2, insertedWolis.size());
    }
	
    //Test method for SFS_WorkOrderController.createServiceAppointment
    @isTest
    static void shouldCreateServiceAppointment() {
        WorkOrder wo = getWorkOrder();
        Schema.Location loc = [ SELECT Id, VisitorAddressId, VisitorAddress.Street, VisitorAddress.City, VisitorAddress.State, VisitorAddress.PostalCode, 
                               VisitorAddress.Country FROM Location LIMIT 1 ];
        Datetime startDt = wo.StartDate;
        
        Test.startTest();
        ServiceAppointment sa = SFS_WorkOrderController.createServiceAppointment( wo,loc, startDt);
        Test.stopTest();
        
        Assert.isNotNull(sa.Id);
        ServiceAppointment dbSa = [ SELECT Id, Status, Subject, ParentRecordId FROM ServiceAppointment WHERE Id = :sa.Id ];
        Assert.areEqual('Completed', dbSa.Status);
        Assert.areEqual(wo.Id, dbSa.ParentRecordId);
    }

    
    @isTest
    static void shouldReturnServiceResource() {
        Test.startTest();
        ServiceResource sr = SFS_WorkOrderController.getServiceResource();
        Test.stopTest();

        Assert.isNotNull(sr);
        Assert.isNotNull(sr.Id);
    }
	
    //Test method for SFS_WorkOrderController.createServiceAppointment
    @isTest
    static void shouldCreateAssignedResource() {
        WorkOrder wo = getWorkOrder();
        Schema.Location loc = [ SELECT Id, VisitorAddressId, VisitorAddress.Street, VisitorAddress.City, VisitorAddress.State, 
                               VisitorAddress.PostalCode, VisitorAddress.Country FROM Location LIMIT 1 ];
        ServiceAppointment sa = SFS_WorkOrderController.createServiceAppointment( wo, loc, wo.StartDate );
        ServiceResource sr = SFS_WorkOrderController.getServiceResource();

        Test.startTest();
        SFS_WorkOrderController.createAssignedResource(sa.Id, sr.Id);
        Test.stopTest();

        Integer countAR = [ SELECT COUNT() FROM AssignedResource WHERE ServiceAppointmentId = :sa.Id AND ServiceResourceId = :sr.Id ];
        Assert.areEqual(1, countAR);
    }

    //Test method for SFS_WorkOrderController.createTimesheet
    @isTest
    static void shouldCreateTimesheet() {
        ServiceResource sr = SFS_WorkOrderController.getServiceResource();
        Date startDate = Date.today();
        Date endDate = Date.today();
        
        Test.startTest();
        Timesheet ts = SFS_WorkOrderController.createTimesheet( sr.Id, startDate, endDate );
        Test.stopTest();

        Assert.isNotNull(ts.Id);
        Assert.areEqual('Approved', ts.Status);
    }
	
    //Test method for Time Sheet Entries
    @isTest
    static void shouldCreateTimesheetEntries() {
        WorkOrder wo = getWorkOrder();
        Schema.Location loc = [ SELECT Id, VisitorAddressId, TimeZone FROM Location LIMIT 1 ];
        Datetime laborStart = Datetime.now();
        Datetime laborEnd = laborStart.addHours(3);
        Datetime travelStart = laborStart.addHours(-2);
        Datetime travelEnd = laborStart;
        
        List<WorkOrderLineItem> wolis = SFS_WorkOrderController.createWorkOrderLineItems( wo, loc, travelStart, travelEnd, laborStart, laborEnd);
        ServiceResource sr = SFS_WorkOrderController.getServiceResource();
        Timesheet ts = SFS_WorkOrderController.createTimesheet( sr.Id, Date.today(), Date.today());
        
        Test.startTest();
        SFS_WorkOrderController.createTimesheetEntries( ts.Id, wo, loc, wolis);
        Test.stopTest();

        List<TimeSheetEntry> entries = [ SELECT Id, Type FROM TimeSheetEntry WHERE TimeSheetId = :ts.Id ];
        Assert.areEqual(2, entries.size());
    }
	
    //Test method to test the creation of all related records
    @isTest
    static void shouldCreateRelatedRecords() {
        WorkOrder wo = getWorkOrder();

        System.assertNotEquals( null, wo.SFS_Actual_Resolution_Date__c, 'SFS_Actual_Resolution_Date__c must be set' );
        System.assertNotEquals(null, wo.EndDate, 'EndDate must be set');
        System.assertNotEquals(null, wo.LocationId, 'LocationId must be set');

        Integer totalHours = TRAVEL_HOURS + LABOR_HOURS;
        DateTime expectedEnd = wo.SFS_Actual_Resolution_Date__c;
        DateTime expectedStart = expectedEnd.addHours(-totalHours);

        Test.startTest();
        SFS_WorkOrderController.createRelatedRecords(wo);
        Test.stopTest();

        // Assert WOLIs
        List<WorkOrderLineItem> wolis = [ SELECT Id, SFS_Line_Type__c, StartDate, EndDate FROM WorkOrderLineItem WHERE WorkOrderId = :wo.Id ];
        Assert.areEqual(2, wolis.size(), 'Should create Labor + Travel WOLI');

        // Assert Service Appointment - this is where your error was
        ServiceAppointment sa = [ SELECT Id, SchedStartTime, SchedEndTime, DueDate, EarliestStartTime, ParentRecordId, Status FROM ServiceAppointment WHERE ParentRecordId = :wo.Id LIMIT 1 ];
        
        Assert.isNotNull(sa.Id);
        Assert.areEqual('Completed', sa.Status);

        // Assert Assigned Resource
        Integer arCount = [ SELECT COUNT() FROM AssignedResource WHERE ServiceAppointmentId = :sa.Id ];
        Assert.areEqual(1, arCount, 'Should create 1 AssignedResource');

        // Assert Timesheet
        Timesheet ts = [ SELECT Id, StartDate, EndDate, ServiceResourceId, Status FROM Timesheet LIMIT 1 ];
        
        Assert.isNotNull(ts.Id);
        Assert.areEqual('Approved', ts.Status);
        Assert.areEqual(expectedStart.date(), ts.StartDate);
        Assert.areEqual(wo.EndDate.date(), ts.EndDate);

        // Assert Timesheet Entries
        List<TimeSheetEntry> entries = [ SELECT Id, Type, StartTime, EndTime FROM TimeSheetEntry WHERE TimeSheetId = :ts.Id ];
        Assert.areEqual( 2, entries.size(), 'Should create Labor + Travel TimeSheetEntry' );
    }
    
    @isTest
    static void shouldLogErrorWhenCreateRelatedRecordsFails() {
        WorkOrder wo = getWorkOrder();
        wo.SFS_Actual_Resolution_Date__c = null; 

        Test.startTest();
        try {
            SFS_WorkOrderController.createRelatedRecords(wo);
            Assert.fail('Should have thrown exception');
        } catch (Exception e) {
            // expected
            Assert.isTrue(e.getMessage().contains('null') || e instanceof NullPointerException);
        }
        Test.stopTest();

        // Verify log was created by the catch in createRelatedRecords
        List<SVC_ErrorLog__c> logs = [SELECT Description__c FROM SVC_ErrorLog__c WHERE Exception__c LIKE '%Unhandled exception in SFS_WorkOrderController createRelatedRecords method%'];
        Assert.isTrue(logs.size() >= 1, 'Should log unhandled exception from createRelatedRecords');
        Assert.isTrue(logs[0].Description__c.contains('LINE NUMBER'));
    }
    
    @IsTest
	static void shouldCreateAssignedResourceException() {
    	WorkOrder wo = getWorkOrder();
    	Schema.Location loc = [SELECT Id, VisitorAddressId, VisitorAddress.Street, VisitorAddress.City, VisitorAddress.State, VisitorAddress.PostalCode, VisitorAddress.Country FROM Location LIMIT 1];
    	ServiceAppointment sa = SFS_WorkOrderController.createServiceAppointment(wo, loc, wo.StartDate);
    	ServiceResource sr = SFS_WorkOrderController.getServiceResource();

    	SFS_WorkOrderController.createAssignedResource(sa.Id, sr.Id);

    	try {
       		SFS_WorkOrderController.createAssignedResource(sa.Id, sr.Id); 
        	Assert.fail('Expected exception');
    	} 
        catch (Exception e) {
        List<SVC_ErrorLog__c> err = [SELECT Description__c FROM SVC_ErrorLog__c WHERE Exception__c LIKE '%Error occurred while creating Assigned resource%' ORDER BY CreatedDate DESC LIMIT 1];
        System.assertEquals(1, err.size());
        System.assert(err[0].Description__c.contains('STACK TRACE'));
    	} 
	}
    
    @isTest
	static void shouldCreateServiceAppointmentException() {
    	WorkOrder wo = getWorkOrder();
    	Schema.Location loc = [SELECT Id, VisitorAddressId, VisitorAddress.Street, VisitorAddress.City, VisitorAddress.State, VisitorAddress.PostalCode, VisitorAddress.Country FROM Location LIMIT 1];

    	wo = getWorkOrder(); 
    	try {
        	SFS_WorkOrderController.createServiceAppointment(wo, loc, null);
        	Assert.fail('Should throw for null startDate');
    	} catch (Exception e) {
        Assert.isTrue([SELECT COUNT() FROM SVC_ErrorLog__c WHERE Exception__c LIKE '%Error occurred while creating Service Appointment%'] >= 1);
    	}
	}
}