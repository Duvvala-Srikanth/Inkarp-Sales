trigger BlockDupeContact on Contact (before insert) {
    DuplicateBlocker.blockContacts(Trigger.new);
}