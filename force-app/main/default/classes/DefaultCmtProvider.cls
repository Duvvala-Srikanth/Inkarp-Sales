public with sharing class DefaultCmtProvider implements CmtProvider {
    public List<Branch_Place_of_Supply__mdt> getAllCmt() {
        return BranchPlaceOfSupplySelector.getAll();
    }
}