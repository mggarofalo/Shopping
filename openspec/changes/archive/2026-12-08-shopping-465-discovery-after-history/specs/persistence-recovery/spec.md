## MODIFIED Requirements

### Requirement: History checkpoints replay rather than skip
An expired checkpoint, or one that cannot be read, SHALL cause a full replay of that store's history. A checkpoint SHALL be saved only after its transactions are merged, so a failed save replays the same transactions on the next pass. Any history failure SHALL retire the open stores into `Groceries unavailable`. An account failure in the work that follows a history pass (below) SHALL count as a history failure; a home-discovery failure SHALL NOT.

#### Scenario: Checkpoint save fails
- **WHEN** saving the checkpoint fails after a merge
- **THEN** no checkpoint is saved and the next pass merges the same transactions again

#### Scenario: History failure
- **WHEN** reading or checkpointing persistent history fails for the open stores
- **THEN** the stores are retired and `Groceries unavailable` appears

### Requirement: Work after a history pass
After each history pass the app SHALL rediscover homes and refresh the personal cart; if that rediscovery fails, the stores SHALL stay open and, as for any discovery failure, the waiting screen SHALL show `Couldn’t load homes`. When the imported transactions change anything other than home-access records, it SHALL also re-read home access and resume pending cart work.

#### Scenario: Imported cart change
- **WHEN** a history pass imports a household cart change from another device
- **THEN** the app re-reads home access and resumes pending cart publications

#### Scenario: Rediscovery fails after a history pass
- **WHEN** a history pass succeeds and the home rediscovery that follows it fails
- **THEN** the stores stay open, `Groceries unavailable` does not appear, and the waiting screen shows `Couldn’t load homes`
