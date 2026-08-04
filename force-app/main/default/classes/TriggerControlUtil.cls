public class TriggerControlUtil {
    public static Boolean isTriggerActive(String triggerName) {
        Trigger_Control__mdt setting = Trigger_Control__mdt.getInstance(triggerName);
        return setting != null && setting.Is_Active__c;
    }
}