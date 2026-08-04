/**
 * LeadConvertInvoker (KAN-149)
 * Invocable wrapper to call LeadConvertController.convertLead from Flows
 */
public with sharing class LeadConvertInvoker {
    public class Input {
        @InvocableVariable(required=true) public Id leadId;
        @InvocableVariable(required=false) public Id accountId; // optional (use existing)
    }
    public class Output {
        @InvocableVariable public Id accountId;
    }

    @InvocableMethod(label='Convert Lead (optional existing Account)')
    public static List<Output> convert(List<Input> listInputs) {
        List<Output> listOut = new List<Output>();
        if (listInputs == null || listInputs.isEmpty()) return listOut;

        for (Input i : listInputs) {
            Output o = new Output();
            Id accId = LeadConvertController.convertLead(i.leadId, i.accountId);
            o.accountId = accId;
            listOut.add(o);
        }
        return listOut;
    }
}