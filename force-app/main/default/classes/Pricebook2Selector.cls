public without sharing class Pricebook2Selector {
    /**
     * Get active price books for selection
     */
    public static List<Pricebook2> getActive() {
        return [
            SELECT Id, Name, IsActive, IsStandard
            FROM Pricebook2
            WHERE IsActive = true
            ORDER BY IsStandard DESC, Name ASC
        ];
    }
}