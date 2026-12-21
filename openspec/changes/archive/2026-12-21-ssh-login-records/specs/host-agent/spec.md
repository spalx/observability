## ADDED Requirements

### Requirement: Every host's SSH login results reach this server
The agent SHALL read the host's `/var/log/auth.log` and send each SSH login result to this server within a minute: a
line from `sshd` or `sshd-session` starting `Accepted `, `Failed ` or `Invalid user `. Each record SHALL have
`service.name` `sshd`, the host's name, the line's own time, and the attributes `ssh.result` (`accepted`, `failed` or
`invalid_user`), `user.name`, `source.address` and `source.port`, with `ssh.method` where the line names one. The
address SHALL be kept as written. Every other line SHALL stay on the host. The agent SHALL read the file read-only,
SHALL NOT run as root to do so, and SHALL start at the file's end and remember how far it read across restarts. This
server SHALL read its own `auth.log` the same way, into its own index, starting at the file's end again after its Collector
restarts.

#### Scenario: A staff login
- **WHEN** someone logs in to alpha-prod with a key from `198.51.100.7`
- **THEN** alpha's index has a record with `service.name` `sshd`, `host.name` `alpha-prod`, `ssh.result` `accepted`,
  `source.address` `198.51.100.7` and `ssh.method` `publickey`

#### Scenario: A scanner's attempt
- **WHEN** `203.0.113.9` tries the user `admin`, which doesn't exist on alpha-prod
- **THEN** alpha's index has a record with `ssh.result` `invalid_user`, `user.name` `admin` and `source.address`
  `203.0.113.9`

#### Scenario: Other lines
- **WHEN** a session is opened or `sudo` runs on alpha-prod
- **THEN** nothing about it reaches this server

#### Scenario: The agent restarts
- **WHEN** the agent is restarted after logins were sent
- **THEN** those logins are not sent again, and logins made while it was down are sent once it is back

#### Scenario: Older hosts' format
- **WHEN** a host writes `Dec 21 20:45:07 host sshd[146637]: Accepted publickey for …`
- **THEN** the record's time is 21 December 20:45:07 UTC of the current year
