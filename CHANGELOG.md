# Changelog

## 1.0.0

Initial Hex release of `jido_chat`.

### Features

- Adds the core `Jido.Chat` adapter contract and canonical chat data model.
- Adds typed thread and channel handles, outbound payloads, file uploads, stream chunks, and normalized inbound event models.
- Adds adapter capability negotiation, fallback behavior, lightweight state/concurrency hooks, and AI history conversion helpers.

<!-- changelog -->

## [v1.3.0](https://github.com/agentjido/jido_chat/compare/v1.2.1...v1.3.0) (2026-12-24)




### Features:

* preserve reply identity and quoted media in canonical messages (#93) by mikehostetler

* preserve audio roles across shared chat types (#79) by Jad Tarabay

* support opt-in attachment edits and reconcile sent message state (#72) by Jad Tarabay

* adapter: add authentication and connection contracts (#68) by Jad Tarabay

### Bug Fixes:

* deps: update Decimal to 3.1.2 for CVE-2026-97853 by mikehostetler

## [v1.2.1](https://github.com/agentjido/jido_chat/compare/v1.2.0...v1.2.1) (2026-10-08)




### Bug Fixes:

* deps: update Zoi and compatible Jido dependencies by mikehostetler

* deps: update mint for security advisory by mikehostetler

* deps: update Mint to 1.10.0 by mikehostetler

## [1.2.0](https://github.com/agentjido/jido_chat/compare/v1.1.0...v1.2.0) (2026-08-21)




### Features:

* cards: extend cards and modal inputs (#53) by mikehostetler

* markdown: harden streamed rendering (#52) by mikehostetler

* concurrency: add bounded burst handling (#51) by mikehostetler

* adapter: add resource and receipt contracts (#50) by mikehostetler

* events: add message lifecycle events (#49) by mikehostetler

* test-kit: publish adapter conformance helpers (#48) by mikehostetler

* preserve stable authors and shallow reply context (#46) by mikehostetler

* add media type resolution policy (#34) by mikehostetler

## [v1.1.0](https://github.com/agentjido/jido_chat/compare/v1.0.2...v1.1.0) (2026-08-06)




### Features:

* adapter: add optional fetch_media/2 callback (#29) by Jad Tarabay

### Bug Fixes:

* deps: update Mint for CVE-2026-59249 by mikehostetler

## [v1.0.2](https://github.com/agentjido/jido_chat/compare/v1.0.1...v1.0.2) (2026-05-28)




### Bug Fixes:

* type: external_message_id can be any type (#22) by Julien

## [v1.0.1](https://github.com/agentjido/jido_chat/compare/v1.0.0...v1.0.1) (2026-05-21)




### Bug Fixes:

* update Hex installation docs by mikehostetler