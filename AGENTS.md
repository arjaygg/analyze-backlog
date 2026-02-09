# AGENTS.md - Team Performance Analysis Toolkit

## Project Overview

This is a forensic performance analysis toolkit for analyzing Azure DevOps (ADO) work item data. The project validates or refutes team performance claims using objective ADO data.

**Purpose:** Systematic analysis of work item history, metrics, and patterns to support data-driven decisions about team performance.

## Critical Architecture Decisions

### TOON vs JSON Usage

**✅ Use TOON for:**
- Configuration input: `docs/context/team_members.toon`, `analysis_config.toon`
- LLM-optimized summaries: Assignment changes, state transitions, event logs
- Tabular reports with consistent fields
- When token efficiency matters (40% savings)

**✅ Use JSON for:**
- ADO API responses: Keep native format, NO conversion
- Deep analysis output: Complex nested metrics
- Intermediate processing: JavaScript object manipulation
- Debugging: Structure matches API docs

**Example:**
```typescript
// Input: TOON
const teamMembers = parseToon('docs/context/team_members.toon');

// API Response: JSON (keep as-is)
const workItems = await adoRequest('/wit/workitems?ids=...');
fs.writeFileSync('data/raw/work_items.json', JSON.stringify(workItems));

// Summary for LLM: TOON
const changes = extractChanges(workItems);
fs.writeFileSync('data/summaries/changes.toon', formatAsToon(changes));
```

### Script Design Principles

1. **NO SCRIPT PROLIFERATION**: Consolidate, don't create new scripts
2. **NO HARDCODING**: Read from TOON config files, not hardcoded values
3. **REUSABILITY**: Scripts should work for any team/project via config
4. **USE EXISTING UTILITIES**: Check `azure-devops-batch` skill first

**Claude Skills Location:**
- `~/.claude/skills/azure-devops-batch/` - Data collection from Azure DevOps
  - Core utilities: `ado-client.ts`, `ado-batch.ts`, `ado-large-data.ts`
- `~/.claude/skills/team-performance-analysis/` - Team metrics and analysis
  - Core utilities: `analyze-team-performance.ts`, `toon-parser.ts`, metric analyzers

## Project Structure

```
project_root/
├── AGENTS.md                    # This file
├── analysis_config.toon         # Analysis configuration (TOON format)
├── docs/
│   ├── README.md                # Documentation index
│   ├── METHODOLOGY.md           # Complete analysis process
│   ├── QUICK_REFERENCE.md       # Copy-paste commands
│   ├── REASSIGNMENT_GAP_SOLUTION.md  # Technical deep dive
│   ├── context/
│   │   └── team_members.toon    # Team roster (TOON format)
│   └── outcome/                 # Analysis reports
└── data/
    └── {date_range}/
        ├── all_work_items_{date_range}.json  # Primary dataset (from azure-devops-batch skill)
        ├── analysis/            # Metrics output (from team-performance-analysis skill)
        ├── history_detailed/    # Update records
        └── supplemental/        # Gap-fill data
```

## Key Configuration

### Required Environment Variables

```bash
export AZURE_DEVOPS_ORG="{your_org}"
export AZURE_DEVOPS_PROJECT="{your_project}"
export AZURE_DEVOPS_PAT="{your_pat_token}"
```

### Team Members Config

**Location:** `docs/context/team_members.toon`

**Format:**
```toon
[N]{display_name,ado_identity,email,status,role}:
  Display Name,ADO Identity <email@domain.com>,email@domain.com,verified,Role
  ...
```

**Scripts MUST read this file instead of hardcoding names.**

## Common Tasks

### Data Collection

Use the `azure-devops-batch` skill to collect work item data:

```bash
cd ~/.claude/skills/azure-devops-batch/scripts
npx tsx fetch-work-item-history.ts
```

**Configuration:** Set environment variables first:
```bash
export AZURE_DEVOPS_ORG="your_org"
export AZURE_DEVOPS_PROJECT="your_project"
export AZURE_DEVOPS_PAT="your_pat"
```

### Run Analysis (Interactive Mode - Recommended)

Use the `team-performance-analysis` skill with interactive prompts:

```bash
cd ~/.claude/skills/team-performance-analysis/scripts
npm run analyze
```

**The skill will prompt you for:**
- Data file location
- Date range (start/end)
- Which metrics to run
- Threshold values
- Output directory

**No config file needed!** The skill will use `analysis_config.toon` as defaults if it exists.

**Output:**
- `{output_dir}/analysis_results.json` - Complete metrics (JSON)
- `{output_dir}/*.toon` - Summaries (TOON format)

### Alternative: File-Based Config (For Automation)

```bash
cd ~/.claude/skills/team-performance-analysis/scripts
npx tsx analyze-team-performance.ts \
  {project_root}/docs/context/team_members.toon \
  {project_root}/analysis_config.toon \
  {project_root}/data/{date_range}/all_work_items_{date_range}.json
```

### Fetch Work Item History

```bash
cd ~/.claude/skills/azure-devops-batch
npx tsx scripts/fetch-work-item-history.ts
```

### Validation Commands

```bash
# Item count
jq 'length' data/{date_range}/all_work_items_{date_range}.json

# Monthly breakdown
jq -r '.[] | .createdDate[0:7]' data/{date_range}/all_work_items_{date_range}.json | sort | uniq -c

# Bug density
jq '[.[] | select(.workItemType == "Bug")] | length' data/{date_range}/all_work_items_{date_range}.json
```

## Code Style & Patterns

### TypeScript (ADO Scripts)

- Use existing `adoRequest()` from `ado-client.ts`
- Batch operations: 50 items/batch with rate limiting
- Error handling: Catch ADO API errors, log clearly
- Progress output: Show every 20 items processed
- TOON import: `import { parseToon } from '@toon-format/toon'`

### Python (Analysis)

- Use existing `analyze_existing_data_deep.py` as template
- Work with JSON from ADO API (no conversion needed)
- Calculate industry-standard metrics (completion %, bug density, cycle time)
- Output nested JSON for results

### Bash (Wrappers)

- Minimal logic - mostly call TypeScript/Python scripts
- Set env vars, validate prerequisites, run scripts
- Use for orchestration, not business logic

## Known Limitations

### ADO API Limitations

1. **HTTP 415 errors** on complex WIQL queries (esp. `ChangedBy` field)
2. **Query by current assignment** misses reassigned items
3. **Time tracking fields** may be NULL or inconsistent

**Workarounds:**
- Query by area path, filter by history
- Manual gap identification and supplemental fetching
- Focus on count-based metrics, not time-based

### Data Collection Gap

**Problem:** Standard queries miss items reassigned away before collection.

**Example Scenario:**
- Day 1: Work item assigned to Team Member A
- Day 5: Reassigned to Team Member B (still same team)
- Day 30: Reassigned to Person C (different team)
- Day 35: Data collection runs → Item NOT captured (currently assigned to Person C)

**Solution:** Two-phase collection (query area + check history)
**Status:** Documented in `REASSIGNMENT_GAP_SOLUTION.md`, not yet implemented with TOON

## Testing Strategy

### Data Validation

Always cross-check:
1. Total item count matches expectations
2. Date ranges are correct
3. All team members have items
4. No obvious gaps (check known work items manually)

### Analysis Validation

Compare multiple methods:
```bash
# Method 1: Direct jq
jq '[.[] | select(.state == "Done")] | length' data/file.json

# Method 2: Python script output
jq '.monthly_completion."2025-07".completed' data/deep_analysis/results.json

# Should match or explain difference
```

## Security Considerations

- **PAT tokens**: NEVER commit to git
- **Use env vars**: `AZURE_DEVOPS_PAT` only
- **Data files**: Git-ignored in `/data/` (contains real work items)
- **Team names**: OK to commit (already public in ADO)

## Documentation Standards

### For Code Changes

- Update `METHODOLOGY.md` if process changes
- Update `QUICK_REFERENCE.md` if commands change
- Keep `AGENTS.md` (this file) current with patterns

### For Analysis Reports

- Professional tone: factual, no emotional language
- Back claims with data: cite file + metric
- Document limitations: be transparent about gaps
- Cross-reference: link related sections

**Anti-patterns:**
- ❌ "This is your moment" / emotional appeals
- ❌ "morally wrong" / value judgments
- ❌ Unverified claims without data citation

## Common Pitfalls

1. **Creating new scripts** when should consolidate existing ones
2. **Hardcoding team members** instead of reading from TOON
3. **Converting API responses** to TOON (keep as JSON)
4. **Script proliferation** instead of parameterization
5. **Ignoring existing ADO utilities** and reinventing them
6. **Emotional documentation** instead of professional factual tone

## Dependencies

### Node.js/TypeScript
```bash
cd ~/.claude/skills/azure-devops-batch
npm install  # Already has ADO client utilities
npm install @toon-format/toon  # TODO: Add for TOON support
```

### Python
```bash
pip3 install requests  # For ADO API
# Standard lib used: json, datetime, statistics
```

### System
- `jq` - JSON querying
- `bash` - Script orchestration
- `git` - Version control (not tracking /data/)

## Quick Reference Links

- **Full Methodology:** `docs/METHODOLOGY.md`
- **Quick Commands:** `docs/QUICK_REFERENCE.md`
- **Gap Analysis:** `docs/REASSIGNMENT_GAP_SOLUTION.md`
- **Latest Findings:** `docs/outcome/` (latest analysis report)
- **Team Config:** `docs/context/team_members.toon`

## TODOs for Future Agents

- [x] ~~Install TOON SDK~~ - Built custom TOON parser (no external SDK needed)
- [x] ~~Consolidate scripts~~ - Replaced with skills (azure-devops-batch, team-performance-analysis)
- [x] ~~Implement TOON config file reading~~ - Done in team-performance-analysis skill
- [x] ~~Create `analysis_config.toon`~~ - Created with example
- [x] ~~Use TOON input, keep JSON for API responses~~ - Implemented in skills
- [x] ~~Generate TOON summaries~~ - All metrics export TOON format
- [ ] Remove deprecated scripts in `/scripts/` directory
- [ ] Add additional metrics to team-performance-analysis (work-item-age, work-patterns, etc.)
- [ ] Create comparative analysis features (period-over-period, team-vs-team)

---

**Last Updated:** November 22, 2025
**Primary Contact:** See project documentation
**Purpose:** Team performance analysis toolkit using Azure DevOps data
