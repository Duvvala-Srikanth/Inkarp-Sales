public with sharing class OpportunityService {
    /**
     * Create three sample Opportunity records.
     * @return List<Opportunity> created opportunities
     */
    public static List<Opportunity> createSampleOpportunities() {
        List<Opportunity> listOpportunitiesToInsert = new List<Opportunity>();
        Date dtClose = Date.today().addDays(30);

        listOpportunitiesToInsert.add(new Opportunity(
            Name = 'Auto Opp 1',
            CloseDate = dtClose,
            StageName = 'Prospecting',
            Amount = 1000
        ));

        listOpportunitiesToInsert.add(new Opportunity(
            Name = 'Auto Opp 2',
            CloseDate = dtClose,
            StageName = 'Prospecting',
            Amount = 2000
        ));

        listOpportunitiesToInsert.add(new Opportunity(
            Name = 'Auto Opp 3',
            CloseDate = dtClose,
            StageName = 'Prospecting',
            Amount = 3000
        ));

        if (!listOpportunitiesToInsert.isEmpty()) {
            insert listOpportunitiesToInsert;
        }

        return listOpportunitiesToInsert;
    }
}