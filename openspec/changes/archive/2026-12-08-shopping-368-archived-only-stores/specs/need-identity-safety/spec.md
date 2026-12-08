## MODIFIED Requirements

### Requirement: Identity exceptions
Exceptions: a one-time save naming a duplicated store SHALL fail with `scopeChanged`; catalog and store reads SHALL silently leave out records with the all-zero UUID.

#### Scenario: Identity exceptions
- **WHEN** a one-time save names a store whose ID matches two records
- **THEN** it fails with `scopeChanged`
