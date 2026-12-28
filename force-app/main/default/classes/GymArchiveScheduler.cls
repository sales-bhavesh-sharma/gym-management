/**
 * @description Monthly Schedulable wrapper for GymArchiveBatch (1st of every month at 2:00 AM: 0 0 2 1 * ?).
 */
@SuppressWarnings('PMD.ApexDoc')
public with sharing class GymArchiveScheduler implements Schedulable {

    /**
     * @description Executes GymArchiveBatch with batch size 50.
     */
    public void execute(SchedulableContext sc) {
        Database.executeBatch(new GymArchiveBatch(), 50);
    }
}
