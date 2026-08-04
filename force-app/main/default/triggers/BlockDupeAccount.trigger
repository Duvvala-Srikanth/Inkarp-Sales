trigger BlockDupeAccount on Account (before insert) {
    DuplicateBlocker.blockAccounts(Trigger.new);
}