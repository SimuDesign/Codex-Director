# Architecture

Codex Director separates local source discovery from Director-owned projections and presentation.

## Layers

- **DirectorCore** discovers local resources, parses allowlisted evidence, coordinates refresh, persists projections and evaluations, and builds capability packages.
- **DirectorUI** renders the eight primary destinations, detail flows, settings, export flow, themes, localization, and accessibility states.
- **CodexDirectorApp** owns application composition, dependency injection, windows, and app-level shared stores.

## Data authority

Agent, Skill, project instruction, plugin, and session files remain source-owned and read-only. SQLite accelerates presentation and stores Director-owned classifications and evaluations; it is not authoritative for capability file content.

Skill purposes come from top-level frontmatter descriptions, including folded
and literal block scalars. Markdown-only manifests may supply a bounded opening
prose paragraph immediately after the title; later sections, lists and code are
not purpose sources. Malformed or empty declarations remain unknown, and newly
extracted text is checked against the persistence privacy allowlist.
Chinese purposes are reviewed offline presentation copy, bound to resource ID,
kind, name and the normalized source SHA-256. Unknown or changed declarations
fall back to their current original text. The catalog does not translate future
capabilities automatically and never changes source files or folder membership.

## Refresh and concurrency

Application surfaces share one refresh coordinator. Source scanning and projection are distinct phases. Cached results appear before background refresh, failures retain the last valid projection, and late or cancelled work cannot overwrite newer state. The enabled menu bar has one app-scoped account-only scheduler: after startup grace it uses exact `com.openai.codex` frontmost identity for a one-minute account cadence, a two-minute cadence for ten minutes after confirmed departure, a five-minute cadence for another active application outside grace, a conservative two-minute cadence when identity is unknown, and a thirty-minute cadence after thirty minutes of aggregate input idle time. It pauses on lock, sleep or Low Power Mode. The monitor reduces transient bundle identity to a safe enum and in-memory departure timestamp; it keeps no application-activity history and reads no window, task or input-event contents. Foreground identity is not evidence of background task execution. The scheduler keeps account-read and local policy/activity deadlines separate, reevaluates policy before every read, and anchors failed reads at stable 5/15/30-minute retry deadlines. One bounded wake checks idle recovery at most once per minute when needed without starting Codex. Opening the popover refreshes missing, expired or at-least-two-minute-old account data through the same coordinator. Account reads also respect the earliest reported reset. The bounded wake-up never starts capability indexing or reads SQLite.

The sanitized app-server snapshot is also composed into Home as the current five-hour and weekly allowance for the canonical Codex source when it is at least as recent as that window's indexed observation. This is a presentation-only merge: indexed observations remain the sole input to the seven-day weekly chart, and live account values are never inserted into session evidence or SQLite history. The account DTO and indexed projection remain separate fields in presentation-cache schema v1 so old caches stay readable.

Daily weekly-allowance values use a stateful accepted-cycle anchor rather than
treating reset-time drift as a new cycle. Natural and early resets require
supporting observation evidence; retired-cycle replays cannot become a new
baseline, and unproved transitions remain unavailable. Daily values and reset
markers share the classifier. The optional `dailyUsageAlgorithmVersion` in the
quota projection preserves presentation-cache schema v1 compatibility: legacy
daily values are hidden until the shared projection coordinator recomputes
them. Current allowance and other cached content remain available. Calculation
upgrades use bounded projection reads, not source scans or session replay;
an intentional unknown daily value has no adjacent-day fallback.

The narrow near-start one-point-decrease case has bounded lookahead: only a
timely reappearance of the accepted anchor with usage strictly above the
pre-drop report supports drift. Equal replay or missing support remains
unknown. Legacy repair is dispatched only after initial loading and persisted
retry restoration, so it cannot invalidate bootstrap's presentation ticket or
bypass a saved retry deadline.

Runtime partial failures are retained by failed source category. CLI MCP
fallback keeps the previous observation time and warning state, without
classifying plugin-provided MCP children as CLI MCP. Successful empty results
still prune their category. Presentation-cache deletion/invalidation fences
compatibility auto-activation within the shared actor; explicit activation
starts the next lifecycle. This is not a new cross-process cache transaction.

## Capability change history

The inventory's verified observation batch feeds one app-scoped
`CapabilityHistoryCoordinator` only after the inventory transaction commits.
The raw batch, not the retained presentation inventory, is the observation
authority. A later rollout parse failure does not erase an already committed
inventory observation. Cache restores, navigation, language/theme/folder
changes and account-only reads do not generate observations or start a second
scanner. Tracking signatures use bounded verified document bytes, separately
from the stable resource-ID and existing FNV identity contracts.

`CapabilityChangeDetector` is a pure state transition over an independent
schema-v1 baseline/events document. First initialization is per reliable scope,
including successfully scanned empty scopes. Absence requires two consecutive
complete available observations of the same scope; failed, omitted or offline
scopes interrupt confirmation. Monotonic sequence orders commits independently
of wall-clock anomalies. Retention is bounded and never discards a current
baseline just to meet the file budget.

Per-scope completeness stays conservative. Cross-source aggregation reports
partial when some sources are usable and others unavailable; all-unavailable
or absent scopes remain unavailable. This source coverage never stands in
for storage readability. The UI keeps source-scan, recording/write access and
page-read failures separate, including readable legacy states whose latest
scan coverage is unavailable. Opening history does not rewrite those states
or repair unavailable sources by scanning.

`CapabilityHistoryStatus.latestObservationSaveFailed` is a nonpersisted actor
status signal: the coordinator distinguishes a failed latest save from an
unreadable retained document even when both use a storage diagnostic. It is
retained with pending submission issues and resets after a successful commit
or confirmed clear. It is not part of the schema-v1 JSON, source data or cache.

`CapabilityHistoryStore` owns bounded loading, privacy validation, a lifetime
cross-process writer lock, same-directory temporary publication and private
permissions. One atomic replacement commits the baseline and events together;
failure preserves the previous state without failing the local index. Epochs
invalidate stale clear/commit/query work. Corrupt, unsupported and over-budget
storage remains visible as unavailable rather than being reset. History is
outside SQLite and is retained when the derived index is deleted.

Timeline pages are lazy metadata reads. Only a selected eligible event requests
a call summary: intersect `[observedAt, nextObservedAt)` (last interval inclusive
through the actual index cutoff) with 7 or 30 local calendar days. SQL aggregates
counts; bounded candidate-evaluation ID batches validate resource, session,
invocation and interval identity in the same database snapshot. Rating edit
time is not the interval clock. Missing, disjoint, invalid or unindexed states
do not query or manufacture zero. Detail tasks are cancellable and guarded by
event, period, history epoch/revision, database identity/generation and evaluation
revision. There is no per-row SQL, unbounded all-history summary or causal score.

## Codex runtime boundary

`CodexRuntimeLocator` resolves an executable in this order: an explicit Director preference, known Codex application locations, then absolute directories from `PATH`. It invokes the executable directly without a shell, applies a timeout and output cap to version probing, and exposes source, compatibility, and execute-permission state. Director never installs Codex, changes `PATH`, edits global Codex configuration, or stores Codex account information.

If no usable runtime is available, filesystem inventory continues without runtime discovery. Capability export records plugin inventory as incomplete instead of claiming that zero plugins are installed.

Each source refresh combines configured project roots from `config.toml` with
local roots reported by Codex desktop's read-only `project/list` app-server
method. The two sources share the existing path-derived project identity and
the same project Agent and Skill scanner. Projects with no local roots are
outside the filesystem inventory. A failed desktop read preserves previously
observed project inventory until a complete read can confirm removal. The
project list does not persist desktop project metadata or absolute paths.

Runtime discovery timestamps are sampled on each discovery pass. Production
plugin inventory uses the located Codex executable's short-lived, read-only
app-server `plugin/installed` request, not the CLI marketplace catalog. The
response is accepted as complete only when it has no marketplace-load errors,
valid canonical installed IDs, and a remote-marketplace witness. Codex can
otherwise suppress remote-fetch errors and return a success-shaped local-only
response. Incomplete reads keep last-observed rows and show an unknown current
plugin count rather than a false zero. A verified plugin identity without a
validated local package path remains countable as a plugin, but its child Skill
inventory is unknown; any last-observed children remain warnings and the Home
combined installed-Skill total stays unknown. The independently installed
Skill count remains visible. Capability export uses the same completeness
rule, and an incomplete list cannot be marked complete in `plugins.json`.
Settings diagnostics retain their last valid result during a source refresh
and reload when that index pass completes.

Rollout parser v1.4.2 recognizes the current top-level `token_usage_record`
and `inter_agent_communication_metadata` envelopes. Token totals use the
record's cumulative `thread_token_usage`, never its per-response or per-turn
value, and do not add it to legacy `token_count` totals. Legacy rate-limit
windows remain a separate evidence stream. On parser upgrade, unchanged 1.2.0
through 1.4.1 rollouts outside the last 30 local calendar days (by both cached
session end and file modification time) retain their checkpoint. Recent files
are transactionally reparsed once; changed older files continue normal indexing.
This bounded policy repairs recent presentation evidence without replaying years
of unchanged archives. Cancellation does not advance an uncommitted checkpoint.
A changing source is not stamped fully current, and append parses recover a
bounded metadata header rather than replaying old calls or token totals.

The streaming JSONL reader tracks consumed bytes separately from bytes already
searched for a newline. Chunk arrivals search only the new byte range, keeping
long-line newline-search work linear without truncating evidence. Compaction
updates both cursors; bounded alias-lookback windows still omit incomplete
tails and do not read through their endpoint. Cooperative cancellation between
chunks does not promise interruption of an arbitrary blocked filesystem call.

Source directory enumeration uses a read-only, no-follow, close-on-exec
descriptor and validates path/descriptor identity before publishing entries.
Enumeration failures or identity changes remain incomplete coverage, never a
successful empty directory. This avoids Foundation's directory-enumerator
path while preserving the existing file size/mtime fingerprint calculation.
The nonblocking open flag does not impose a general filesystem/provider
timeout. Local `SourceDiscovery` diagnostics contain only fixed begin,
probe-end and root-end phases, root kind and positional ordinal/total; source
IDs, paths, names and contents are excluded.

Read-only runtime commands register child termination notification before
launch. Exit confirmation and both bounded/discarding pipe readers complete
the async result together; no separate `waitUntilExit` queue is required.
The watchdog distinguishes timeout requests from normal exits and output-cap
termination. A request to terminate an uncooperative child is not a guaranteed
wall-clock upper bound. Launch failures and concurrent callbacks must complete
their continuation exactly once; raw stderr remains discarded.

Production indexing isolates complete single-project reads through one
long-lived `ProjectSourceReadGate`: a two-second consumer deadline, at most two
actual unfinished workers and lexical-path single flight. The coordinator uses
an asynchronous scanner route while the synchronous API stays compatible.
Timeout/busy/cancelled consumers do not free a still-running worker slot; late
values are discarded, with no database/history publication. Globals, runtime
and sessions do not consume project slots. A saturated gate can leave all
project scopes unavailable; their last verified inventory is retained rather
than represented as a fresh empty result.

Project physical mapping and companion reads use that same gate. Open
global/project uniqueness is deferred when source identity is incomplete;
strict positive evidence inside one verified plugin-package namespace can
still merge its native/runtime aliases. This avoids duplicating a proved
plugin installation because an unrelated old project is unavailable. It does
not introduce source-name priorities or claim physical de-duplication for
unproved entries. Known unavailable project roots are omitted from source
existence review, retaining applicable old missing-source findings only while
their inventory endpoints remain. Manual decisions/evaluations and reliable
history observations retain their established ownership and schemas.

Supported `event_msg/item_completed` CommandExecution and McpToolCall items
provide structured terminal evidence for an existing call, not another call
count. Matching is identifier-based, with terminal failure protected from a
later generic wrapper output. Unknown item shapes, ambiguous identity and
role-less child metadata do not establish specialist capability attribution.
The repair keeps raw commands, output and error bodies transient; persistence
uses existing status, duration and fixed error-category fields only.
An appended terminal result may join a previously committed call through a
pending-only identifier lookback, hard-limited to 16 MiB before the checkpoint.
Partial boundary records, ambiguous aliases and references outside that window
are not guessed: the prior record remains and coverage is qualified as partial.
This does not establish complete all-history attribution. Only changed/new
call deltas are merged; metadata-only appends do not reset prior delegation.

Project registry validation and companion projection accept supported legacy
entries and packages layouts, including v5 explicit native-Agent/Skill
declarations. Native configuration aliases resolve to the existing project
TOML identity; new packages metadata does not manufacture duplicate Agents.
Historical legacy-entry resource IDs and explicit declarations remain compatible
so previously saved membership references are not silently dropped.
`usesSkills` and inverse `invokedBy` retain their declaration source, unique
same-project preference and bounded global previews. Unsupported schemas,
malformed structure, ambiguous references and unavailable files remain
qualified rather than guessed. Relationship projection v3 requests the existing
source refresh independently from rollout-parser upgrade; neither operation
changes folder memberships, evaluations or capability source files.

Agent identity resolution preserves canonical stable IDs and consumes ephemeral
TOML/Brief aliases for both scopes. Explicit paths identify their own configured
scope; named roles prefer the current registered project and otherwise a unique
global candidate. Ambiguity is not guessed. `agent_path` is not a configuration
path and is not used as identity evidence. Actual child metadata emits one launch
observation per child, while `agent_type` supplies request evidence only. Explicit
source ordinals exclude inherited fork history; missing boundaries remain unknown.
Literal read extraction is bounded and never executes shell or JavaScript. A
small tokenizer and top-level statement dispatcher accepts only static literal
declarations/output, allowlisted literal tool calls at supported eager execution
sites, and literal supported aggregate wrappers. A separate finite grammar proves
simple unknown call/await barriers and approved output callbacks or loops before
an earlier prefix may be retained; source outside both grammars is rejected whole,
even when a full JavaScript parser might accept it. It ignores deferred callback,
conditional and loop bodies, rejects interpolation and unverified template/string
escape structure, and stops across supported tagged templates,
unresolved control or unknown top-level evaluation, and stops after delete, update or rebinding of
`tools`, `ALL_TOOLS`, `Promise` and output-helper bindings. One strict read-only
catalog-output grammar may skip `ALL_TOOLS` metadata `filter`/regex `test` plus
an optional object `map` with a static `description.slice`; executable callbacks,
unknown functions, trailing expressions, missing separators, assignments and
regex metasyntax outside literal words, safe separators, grouping, alternation
and optional correctly placed start/end anchors do not pass that grammar. Malformed lexical,
delimiter or regex structure plus input, token and nesting overflow reject the
whole wrapper. Identifier/binding positions, ASCII decimal integers, operators,
line terminators and object-field separators use finite lexical rules; the one
approved C-style result-formatting loop is matched exactly rather than treated
as general loop support. Each synchronous extraction has a local autorelease boundary;
it does not span async indexing or persistence. Exceeding the 64-call
budget retains only the first proven bounded prefix and marks its results
uncertain. A tool call is evidence only when every evaluated argument sibling in
its literal object is static. A supported dynamic sibling, including a simple
reference, call, spread or computed key, may throw or mutate state before the
tool is reached, so the current call is not counted and only earlier proof may
survive with unknown results. Dynamic tool identity and unsafe Shell mutations
are not use evidence. Only a syntax-validated limited suffix may retain earlier proven calls
while marking their result binding uncertain. Aggregate and unawaited calls likewise
remain result-unknown even if the outer wrapper completes, fails or is
interrupted; only a single direct awaited operation can inherit that outer
result. Multiple known manifests are resolved independently. These rules improve
coverage but do not claim complete historical observability.

Derived schema v6 adds nullable allowlisted `evidence_kind` provenance. Legacy
rows and cached JSON remain readable. Capability aggregates use an indexed view
that excludes delegation requests and redundant own-Agent Brief/structured events
when an actual child launch exists. Raw normalized evidence remains available.
Other Brief and Skill reads remain inferred observations, not proof of complete
workflow execution or effectiveness. No prompts, raw arguments/outputs, paths or
role instructions enter the new field.

## Capability-folder usage presentation

`CapabilityFolderUsagePreferences` stores only the independent seven/thirty-day
period; AppLaunchState shares it across windows and validation hosts use memory
storage. The four capability library models now share this same preference;
their independent presentation period is included in row/text cache identity.
Missing or invalid period values default to thirty days, and capability lists
default to descending observed counts; valid remembered periods and in-session
folder/Tab sort overrides remain authoritative. Usage/name/modified sort changes
retain the selected period. The existing Core period-specific
sort cases remain backward-compatible but are absent from native menus. There
is no Core query, schema, cache or preference-key migration. Changing the period
publishes presentation state only. The existing app-scoped
folder loader obtains both windows in one bounded batch from the normalized
usage view, with no project filter. Ownership and membership remain separate
from usage-project scope. Every row, including related-preview Skills, uses its
own stable resource ID; shared Skill calls are not summed into Agent counts.
Usage/name sorting consumes this cached dictionary. An absent dictionary means
pending (`—`); an absent resource/window after successful computation means
no attributed record (`0`), not proof of non-use. Evidence qualifiers remain
in localized help/AX/details. Companion shared-session evidence stays seven-day
and noncausal. Parser v1.4.2 may trigger only the bounded recent checkpoint
repair described above; it does not introduce a schema, cache, manifest or
preference migration.

## Capability packages

Exports use manifest v1 with checksums, logical roots, path placeholders, plugin inventory, dependency inventory, and bilingual recovery instructions. Packages are local and unencrypted. The app verifies the completed ZIP before moving it to the user-selected destination.

Export staging, archive verification and restore share application resource
limits without changing manifest v1: 512 MiB input/expanded bytes, 20,000 entries
including directories, 64 MiB per regular file, 8 MiB per root metadata file,
64 KiB per link and 4,096 UTF-8 bytes/64 components per entry path. Declared and
actual streaming sizes, arithmetic, CRC and local symlink headers are checked.
Oversized older ZIPs remain unchanged. Only direct relative links to included
real files/directories are portable; dangling/chain/omitted targets are rejected.
Malformed project selections are rejected before source discovery rather than
being used to construct a trapping dictionary.

Restore uses the same manifest v1 verifier but keeps the package in an isolated
temporary extraction owned by an app-scoped `CapabilityRestoreCoordinator`.
Global roots are fixed to the current user's approved Agent, Skill, and
instruction locations; each project requires an explicit in-memory folder
mapping. Preflight classifies each entry as create, identical skip, or
conflict, treats an existing `AGENTS.md` as a conflict, and groups Agent
configuration/Brief pairs and Skill directories atomically. The coordinator
shares a migration lock with export and rechecks the archive and targets before
writing. Target access is anchored to the approved Home/project directory file
descriptor; every descendant is traversed with no-follow `*at` operations. An
operation-scoped mode-0700 quarantine is prepared under every approved root
before the first target write. Files, directories, and symlinks receive a
pre-create journal record under unpredictable same-directory staging names;
creation is then followed by descriptor binding and exclusive
`renameatx_np(RENAME_EXCL)` publication. Relative
symlink targets are resolved again through the approved root descriptor with
no-follow traversal before and after publication. A staged symlink is first
observed with `fstatat(AT_SYMLINK_NOFOLLOW)`, then opened with `O_SYMLINK`; an
immediate `fstat` must match that observation exactly before the FD-derived
identity enters the journal. The staging name is matched to the held FD again
before publication, and the final name plus target are matched again after
publication. Rollback records close-on-
exec parent/object descriptors, inode, hash, type, mode, and placeholder path
for every created item. Production cleanup contains no destructive unlink.
Cancellation, failure, and in-session Undo move verified unchanged objects
atomically from their logical names into the operation quarantine and preserve
them there; changed, replaced, moved, nonempty, or uncertain objects stay in
place and are reported. If post-create descriptor binding itself fails, the
unpredictable staging name is left in place and reported because its current
pathname cannot safely prove object ownership. A final rename race is verified after movement and any
replacement is returned to its original name when possible. Quarantine content
is never automatically destroyed. Its raw local URL remains in memory only for
the explicit Finder reveal action. A generation
guard defers sheet-close discard and migration-lock release until active
restore/undo cleanup has reached a terminal state. No
raw target path or restore receipt is persisted. Package content is never
executed, merged, uploaded, or used to install plugins/dependencies. Conflict
review shows capped redacted text differences or binary metadata only, plus
the concrete read-only plugin and dependency checklists.

## Privacy boundary

Only allowlisted normalized evidence reaches persistence. Prompts, arguments, raw outputs, credentials, cookies, session bodies, and unredacted personal paths are excluded.

Installed Skills is the independent-install category. The catalog retains
plugin-provided Skill resources and their parent attribution for folder and
plugin evidence, but excludes them from Installed Skills totals, library rows,
and seven/thirty-day rankings. A versioned Home-ranking scope marker makes
older plugin-inclusive cache rows pending until a bounded background upgrade;
the independent count remains available from the compatible cache field.

## Capability folders

Capability Folders is a presentation-only projection over the current Agent and
Skill directory. Global and project folders are derived from configuration
ownership; plugin-provided Skills are included in Global while plugin packages,
system capabilities, instructions, MCP, tools, and stale caches are excluded.
The independent `CapabilityFolderStore` persists only custom folder definitions
and many-to-many stable resource-ID memberships under its dedicated UserDefaults
key. New installs create an empty Self Training folder; existing memberships
remain unchanged across refreshes and upgrades. There is no automatic
classification, implicit membership, network access, or source-file write.

Entry search filters localized folder display names in DirectorUI and preserves
folder order. Interior and import search use the existing capability projection.
Shared native search/menu fields own full painted hit geometry without adding
queries, preference writes or indexing work.

Custom folders can be renamed, deleted, reordered, searched, and populated from
the current eligible directory through one validated atomic preference write.
Each folder exposes Agent & Companion Skills, Agent, and Skill presentation tabs. Explicit
declarations and near-seven-day co-observation evidence are separate, and a
related capability outside the current folder is preview-only. Memberships may
contain resources that are temporarily absent so a later directory projection
can restore them. Folder preferences survive derived-index deletion and are not
included in manifest v1 capability packages. Legacy capability-grouping
preferences are discarded only after the new folder document is successfully
written.

Global Agent discovery pairs a top-level `<role>.toml` with a uniquely matching
`<role>/agent.md` Brief as one stable resource. The resolver reads both local
documents for explicit declarations while retaining TOML-only and Brief-only
compatibility. Relationship history is a separate batch projection: the App
Model materializes indexed invocations once per seven-day snapshot and maps
distinct-session co-observation to relation IDs; co-observation never proves
that an Agent invoked a Skill.

## Home usage ranking periods

Home usage rankings expose recent-seven and recent-thirty local natural-day
views without changing the seven-day library, detail, relationship, or quota
contracts. One bounded thirty-day SQLite read conditionally aggregates both
periods per stable resource ID. Both Top 10 projections are published and cached
atomically; changing the selected period is therefore an in-memory presentation
operation and cannot start indexing, refresh work, account reads, or a new
database query.

The schema-v1 presentation cache keeps its original ranking fields as the
seven-day compatibility payload and adds an optional thirty-day ranking set.
`nil` means the older cache has not computed that projection, while a present
empty set means the query completed with no observed calls. The selected period
is a separate app-owned UserDefaults value containing only `7d` or `30d`; it
defaults to thirty days without overwriting valid remembered choices and contains
no resource metadata or usage evidence.


## On-demand quota history — 1.7.0

Quota history is a separate read-only projection over existing weekly
`quota_snapshots`, not an expansion of the startup cache. A fixed source,
60-local-day context plus its predecessor is read consistently, classified
once and aggregated into compact day/transition DTOs. The 7/30/60 controls
slice that same result in memory. Historical unknown recovery has its own
policy while the Home seven-day wrapper retains its existing fail-closed
semantics. Comparison eligibility includes database identity, source, timezone,
natural day and effective inclusive/exclusive cutoff; different cutoffs are
not automatically algorithm conflicts. Matching-input conflicting values
become an explicit unknown history day.

Quota history is a full sidebar page immediately after Home; the Home shortcut
navigates to that same route. Its explicit source selection uses the stable
raw selection rather than the current-value model's first-source fallback.
Missing sources remain unavailable until an explicit choice is made.

Per-window controllers own cancellable, generation-guarded requests and
browsing state. Page activation opens one guarded read; leaving closes only
the captured session and cancels unfinished work. No modal close action or
Escape-to-Home behavior remains. An app-shared preference stores only the independent period.
Successful index replacement invalidates visible history; account-only
updates alter current values without rereading history or changing historical
freshness. Closing, deletion and epoch changes prevent late publication.
No history polling, new account identity, live journal, schema/parser/cache
migration or source replay is introduced. History remains disposable with
the derived index; source buckets cannot establish same-account continuity.
