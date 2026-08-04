@IsTest
private class EmailtoCustomObject_Test {

    @IsTest
    static void test_handleInboundEmail_createsNewLead() {
        // Create a mock inbound email
        Messaging.InboundEmail email = new Messaging.InboundEmail();
        email.plainTextBody = 'Test email body';
        email.fromAddress = 'test@example.com';
        email.fromName = 'Test User';
        email.subject = 'Test Subject';

        Messaging.InboundEnvelope envelope = new Messaging.InboundEnvelope();

        // Instantiate the handler
        EmailtoCustomObject handler = new EmailtoCustomObject();

        // Call the handler
        Test.startTest();
        Messaging.InboundEmailResult result = handler.handleInboundEmail(email, envelope);
        Test.stopTest();

        // Assert success
        Assert.areEqual(true, result.success, 'Email processing should succeed');

        // Check that a Lead was created
        List<Lead> leads = [SELECT Id, LastName, Company, LeadSource, Email, Description, UnRegistered_Business__c FROM Lead WHERE Email = 'test@example.com'];
        Assert.areEqual(1, leads.size(), 'One Lead should be created');
        Lead createdLead = leads[0];
        Assert.areEqual('Test User', createdLead.LastName);
        Assert.areEqual('Individual', createdLead.Company);
        Assert.areEqual('Email', createdLead.LeadSource);
        Assert.areEqual('test@example.com', createdLead.Email);
        Assert.areEqual(true, createdLead.UnRegistered_Business__c);
        Assert.isTrue(createdLead.Description.contains('Subject: Test Subject'));
        Assert.isTrue(createdLead.Description.contains('Body: Test email body'));
    }

    @IsTest
    static void test_handleInboundEmail_updatesExistingLead() {
        // Create an existing Lead
        Lead existingLead = new Lead(
            LastName = 'Existing User',
            Company = 'Existing Company',
            Email = 'test@example.com',
            Description = 'Subject: Original Subject\nBody: Original body',
            Purchase_Plan__c = 'Future (3-6 months)'
        );
        insert existingLead;

        // Create a mock inbound email with Re: subject
        Messaging.InboundEmail email = new Messaging.InboundEmail();
        email.plainTextBody = 'Reply body';
        email.fromAddress = 'test@example.com';
        email.fromName = 'Test User';
        email.subject = 'Re: Original Subject';

        Messaging.InboundEnvelope envelope = new Messaging.InboundEnvelope();

        // Instantiate the handler
        EmailtoCustomObject handler = new EmailtoCustomObject();

        // Call the handler
        Test.startTest();
        Messaging.InboundEmailResult result = handler.handleInboundEmail(email, envelope);
        Test.stopTest();

        // Assert success
        Assert.areEqual(true, result.success, 'Email processing should succeed');

        // Check that the existing Lead was updated
        Lead updatedLead = [SELECT Id, Description FROM Lead WHERE Id = :existingLead.Id];
        Assert.isTrue(updatedLead.Description.contains('Subject: Re: Original Subject'));
        Assert.isTrue(updatedLead.Description.contains('Body: Reply body'));
    }

    @IsTest
    static void test_handleInboundEmail_withBinaryAttachment() {
        // Create a mock inbound email with binary attachment
        Messaging.InboundEmail email = new Messaging.InboundEmail();
        email.plainTextBody = 'Test email body';
        email.fromAddress = 'test@example.com';
        email.fromName = 'Test User';
        email.subject = 'Test Subject';

        Messaging.InboundEmail.BinaryAttachment binAtt = new Messaging.InboundEmail.BinaryAttachment();
        binAtt.fileName = 'test.pdf';
        binAtt.body = Blob.valueOf('Test attachment content');
        email.binaryAttachments = new List<Messaging.InboundEmail.BinaryAttachment>{binAtt};

        Messaging.InboundEnvelope envelope = new Messaging.InboundEnvelope();

        // Instantiate the handler
        EmailtoCustomObject handler = new EmailtoCustomObject();

        // Call the handler
        Test.startTest();
        Messaging.InboundEmailResult result = handler.handleInboundEmail(email, envelope);
        Test.stopTest();

        // Assert success
        Assert.areEqual(true, result.success, 'Email processing should succeed');

        // Check that a Lead was created
        Lead createdLead = [SELECT Id FROM Lead WHERE Email = 'test@example.com' LIMIT 1];
        Assert.areNotEqual(null, createdLead.Id);

        // Check that ContentVersion was created
        List<ContentVersion> cvs = [SELECT Id, Title, PathOnClient, FirstPublishLocationId FROM ContentVersion WHERE FirstPublishLocationId = :createdLead.Id];
        Assert.areEqual(1, cvs.size(), 'One ContentVersion should be created');
        ContentVersion cv = cvs[0];
        Assert.areEqual('test', cv.Title);
        Assert.areEqual('/test.pdf', cv.PathOnClient);
    }

    @IsTest
    static void test_handleInboundEmail_withTextAttachment() {
        // Create a mock inbound email with text attachment
        Messaging.InboundEmail email = new Messaging.InboundEmail();
        email.plainTextBody = 'Test email body';
        email.fromAddress = 'test@example.com';
        email.fromName = 'Test User';
        email.subject = 'Test Subject';

        Messaging.InboundEmail.TextAttachment txtAtt = new Messaging.InboundEmail.TextAttachment();
        txtAtt.fileName = 'notes.txt';
        txtAtt.body = 'Text attachment content';
        email.textAttachments = new List<Messaging.InboundEmail.TextAttachment>{txtAtt};

        Messaging.InboundEnvelope envelope = new Messaging.InboundEnvelope();

        // Instantiate the handler
        EmailtoCustomObject handler = new EmailtoCustomObject();

        // Call the handler
        Test.startTest();
        Messaging.InboundEmailResult result = handler.handleInboundEmail(email, envelope);
        Test.stopTest();

        // Assert success
        Assert.areEqual(true, result.success, 'Email processing should succeed');

        // Check that a Lead was created
        Lead createdLead = [SELECT Id FROM Lead WHERE Email = 'test@example.com' LIMIT 1];
        Assert.areNotEqual(null, createdLead.Id);

        // Check that ContentVersion was created
        List<ContentVersion> cvs = [SELECT Id, Title FROM ContentVersion WHERE FirstPublishLocationId = :createdLead.Id];
        Assert.areEqual(1, cvs.size(), 'One ContentVersion should be created for text attachment');
        Assert.areEqual('notes', cvs[0].Title);
    }

    @IsTest
    static void test_handleInboundEmail_htmlBodyFallback() {
        // Create a mock inbound email with HTML body (no plain text)
        Messaging.InboundEmail email = new Messaging.InboundEmail();
        email.htmlBody = '<p>Test HTML body</p>';
        email.plainTextBody = null;
        email.fromAddress = 'test@example.com';
        email.fromName = 'Test User';
        email.subject = 'Test Subject';

        Messaging.InboundEnvelope envelope = new Messaging.InboundEnvelope();

        // Instantiate the handler
        EmailtoCustomObject handler = new EmailtoCustomObject();

        // Call the handler
        Test.startTest();
        Messaging.InboundEmailResult result = handler.handleInboundEmail(email, envelope);
        Test.stopTest();

        // Assert success
        System.assertEquals(true, result.success, 'Email processing should succeed');

        // Check that a Lead was created with HTML body
        Lead createdLead = [SELECT Id, Description FROM Lead WHERE Email = 'test@example.com'];
        System.assert(createdLead.Description.contains('Body: <p>Test HTML body</p>'));
    }

    @IsTest
    static void test_handleInboundEmail_missingAttachmentFileName() {
        // Create a mock inbound email with attachment but no filename
        Messaging.InboundEmail email = new Messaging.InboundEmail();
        email.plainTextBody = 'Test email body';
        email.fromAddress = 'test@example.com';
        email.fromName = 'Test User';
        email.subject = 'Test Subject';

        Messaging.InboundEmail.BinaryAttachment binAtt = new Messaging.InboundEmail.BinaryAttachment();
        binAtt.fileName = '';
        binAtt.body = Blob.valueOf('Test attachment content');
        email.binaryAttachments = new List<Messaging.InboundEmail.BinaryAttachment>{binAtt};

        Messaging.InboundEnvelope envelope = new Messaging.InboundEnvelope();

        // Instantiate the handler
        EmailtoCustomObject handler = new EmailtoCustomObject();

        // Call the handler
        Test.startTest();
        Messaging.InboundEmailResult result = handler.handleInboundEmail(email, envelope);
        Test.stopTest();

        // Assert success
        System.assertEquals(true, result.success, 'Email processing should succeed');

        // Check that a Lead was created
        Lead createdLead = [SELECT Id FROM Lead WHERE Email = 'test@example.com' LIMIT 1];
        System.assertNotEquals(null, createdLead.Id);

        // Check that ContentVersion was created with default filename
        List<ContentVersion> cvs = [SELECT Id, Title FROM ContentVersion WHERE FirstPublishLocationId = :createdLead.Id];
        System.assertEquals(1, cvs.size());
        System.assertEquals('attachment', cvs[0].Title);
    }

    @IsTest
    static void test_getTitleFromFileName() {
        // This tests the helper method indirectly through the public method
        // Files with extensions should have title without extension
        Messaging.InboundEmail email = new Messaging.InboundEmail();
        email.plainTextBody = 'Test';
        email.fromAddress = 'test@example.com';
        email.fromName = 'Test';
        email.subject = 'Test';

        Messaging.InboundEmail.BinaryAttachment binAtt = new Messaging.InboundEmail.BinaryAttachment();
        binAtt.fileName = 'document.pdf';
        binAtt.body = Blob.valueOf('content');
        email.binaryAttachments = new List<Messaging.InboundEmail.BinaryAttachment>{binAtt};

        Messaging.InboundEnvelope envelope = new Messaging.InboundEnvelope();
        EmailtoCustomObject handler = new EmailtoCustomObject();

        Test.startTest();
        handler.handleInboundEmail(email, envelope);
        Test.stopTest();

        Lead createdLead = [SELECT Id FROM Lead WHERE Email = 'test@example.com' LIMIT 1];
        ContentVersion cv = [SELECT Title FROM ContentVersion WHERE FirstPublishLocationId = :createdLead.Id];
        System.assertEquals('document', cv.Title);
    }
}