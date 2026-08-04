// create by K.siva Prasad to share leads and opportunities with out manual enter in all records only we need to edit in accout then all existing record that contain account will automatically share 

trigger AccountProductManagerSharingTrigger
on Account (after update) {

    OpportunityShareService.syncFromAccountChanges(
        Trigger.newMap,
        Trigger.oldMap
    ); 
    
       LeadSharingService.syncFromAccountChanges(
        Trigger.newMap,
        Trigger.oldMap
    );
}