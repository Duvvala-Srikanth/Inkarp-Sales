public without sharing class AccountInformation{
    @invocablemethod(label='AccountInformation')
        public static list<string> getinfo (list<string> casenumber){
            list<Case> cases = [select id, Casenumber, Status from Case Where Casenumber= :casenumber[0] limit 1];
            if(cases.size() > 0){
                return new list<string> {cases[0].Status};
            } else{
                return new list<string> {'case number is not valid'};   
                    }
        }
}