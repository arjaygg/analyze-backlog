# ABC Team Performance Analysis - Methodology & Reproducibility Guide

**Purpose:** Complete documentation of data collection, processing, and analysis methods to enable reproduction of this forensic analysis in any future conversation or investigation.

**Date Created:** November 22, 2025
**Last Updated:** November 22, 2025
**Version:** 2.0 - Skill-Based Architecture

---

## Table of Contents

1. [Overview](#overview)
2. [Prerequisites](#prerequisites)
3. [Phase 1: Data Collection](#phase-1-data-collection)
4. [Phase 2: Data Validation](#phase-2-data-validation)
5. [Phase 3: Deep Analysis](#phase-3-deep-analysis)
6. [Phase 4: Work Item History Analysis](#phase-4-work-item-history-analysis)
7. [Phase 5: Gap Analysis](#phase-5-gap-analysis)
8. [Phase 6: Report Generation](#phase-6-report-generation)
9. [Known Limitations](#known-limitations)
10. [Troubleshooting](#troubleshooting)

---

## Overview

This methodology produces a comprehensive forensic analysis of team performance using Azure DevOps work item data. The analysis covers:

- Work volume and completion rates
- Quality metrics (bug density, rework rates, QA rejections)
- Cycle time and velocity
- Sprint planning effectiveness
- Assignment history and reassignments
- Gap identification (missing items)

**Key Insight Discovered:** Standard ADO queries only capture items **currently** assigned to team members, missing items that were worked on then reassigned away. This methodology includes steps to identify and document such gaps.

---

## Prerequisites

### Required Access

1. **Azure DevOps Organization Access**
   - Organization: `bofaz`
   - Project: `AAS`
   - Personal Access Token (PAT) with `Work Items (Read)` permission
   - Store PAT securely (not in code/config files)

2. **Local Environment**
   - Node.js v16+ (for TypeScript scripts)
   - Python 3.8+ (for analysis scripts)
   - jq (for JSON processing)
   - Git (for version control)

3. **Project Structure**
   ```
   analyze_backlog/
   ├── analysis_config.toon              # Optional config (interactive prompts by default)
   ├── data/
   │   └── july_november_2025/
   │       ├── all_work_items_july_november_2025.json
   │       ├── analysis/                 # Metrics output from team-performance-analysis skill
   │       ├── history_detailed/
   │       └── supplemental/
   ├── docs/
   │   ├── context/
   │   │   └── aas_team_members.toon    # Team roster (TOON format)
   │   ├── outcome/
   │   └── METHODOLOGY.md (this file)
   └── Claude Skills (in ~/.claude/skills/):
       ├── azure-devops-batch/           # Data collection
       └── team-performance-analysis/    # Metrics analysis
   ```

### Team Information

**ABC Team Members (Philippines):**
- Jude Marco Bayot
- Christopher Reyes
- James Aaron Constantino
- Erwin Biglang-awa

**Analysis Period:** July 1, 2025 - November 21, 2025

---

## Phase 1: Data Collection

### Step 1.1: Initial Work Item Collection

**Skill:** `azure-devops-batch`

**What it does:**
- Queries ADO for work items assigned to each team member
- Filters by date range
- Combines results into a single JSON file
- Removes duplicates

**Query Logic (WIQL):**
```sql
SELECT [System.Id]
FROM WorkItems
WHERE [System.AssignedTo] = '{TEAM_MEMBER_NAME}'
AND [System.ChangedDate] >= '2025-07-01'
AND [System.ChangedDate] <= '2025-11-21'
```

**How to Run:**
```bash
cd ~/.claude/skills/azure-devops-batch/scripts

# Set environment variables
export AZURE_DEVOPS_ORG="bofaz"
export AZURE_DEVOPS_PROJECT="AAS"
export AZURE_DEVOPS_PAT="your_pat_token_here"

# Run the collection script
npx tsx fetch-work-item-history.ts
```

**Output:**
- File: `data/july_november_2025/all_work_items_july_november_2025.json`
- Format: JSON array of work items
- Expected size: 300-400 items (346 in our analysis)

**Fields Captured:**
```json
{
  "id": 123456,
  "title": "Work item title",
  "workItemType": "Task|Bug|Product Backlog Item",
  "assignedTo": "Team Member Name",
  "state": "New|Active|Done|Resolved|Closed",
  "createdDate": "2025-07-01",
  "closedDate": "2025-07-15",
  "changedDate": "2025-07-15",
  "stateChangeDate": "2025-07-15",
  "priority": 1,
  "severity": "1 - Critical|2 - High|3 - Medium|4 - Low",
  "tags": "tag1; tag2",
  "areaPath": "AAS\\Team\\Area",
  "iterationPath": "AAS\\Sprint 20",
  "originalEstimate": 8.0,
  "remainingWork": 0.0,
  "completedWork": 8.0,
  "parent": 234567 // if work item has a parent
}
```

### Step 1.2: Verify Data Collection

**Quick verification:**
```bash
# Count items
jq 'length' data/july_november_2025/all_work_items_july_november_2025.json

# Show breakdown by team member
jq -r '.[] | .assignedTo' data/july_november_2025/all_work_items_july_november_2025.json | sort | uniq -c

# Show breakdown by work item type
jq -r '.[] | .workItemType' data/july_november_2025/all_work_items_july_november_2025.json | sort | uniq -c

# Check date range
jq -r '.[] | .createdDate' data/july_november_2025/all_work_items_july_november_2025.json | sort | head -1
jq -r '.[] | .createdDate' data/july_november_2025/all_work_items_july_november_2025.json | sort | tail -1
```

**Expected Results:**
- Total items: 300-400
- Each team member: 50-150 items
- Work item types: Mix of Tasks, Bugs, PBIs, User Stories
- Date range: July 2025 - November 2025

### ⚠️ CRITICAL LIMITATION DISCOVERED

**This query method has a fundamental flaw:**

It only captures items **currently assigned** to team members as of the query date (Nov 21). It **misses**:
- Items worked on by team members
- Then reassigned to others
- Before the query runs

**Example:** PBI #2088194
- Assigned to ABC team Oct 3 - Nov 11
- Reassigned to John LaMontagne Nov 11
- Query runs Nov 21 → Not captured (assigned to John, not ABC team)

**Impact:** Work volume and completion rates are UNDERESTIMATED.

### ✅ PERMANENT SOLUTION

**Use the improved collection script:** `/.claude/skills/azure-devops-batch/scripts/fetch-complete-team-workitems.ts`

**How it works:**
1. Query ALL items in date range by Area Path (not by current assignment)
2. Fetch assignment history for each item
3. Include item if team member appears anywhere in assignment history
4. Tag items as "currently assigned" vs "reassigned away"

**Advantages:**
- Captures complete picture of team's work
- No missing items due to reassignments
- Provides reassignment metadata
- Falls back to original method if broad query fails

See [Step 1.3: Complete Collection Method](#step-13-complete-collection-method-recommended) below.

### Step 1.3: Complete Collection Method (RECOMMENDED)

**Skill:** `azure-devops-batch`
**Script:** `fetch-complete-team-workitems.ts`

**What it does:**
- Queries ALL items in area/project for date range
- Checks assignment history for each item
- Includes items where team members were EVER assigned
- Tags items as currently assigned vs reassigned away
- Provides complete reassignment metadata

**How to Run:**

```bash
cd ~/.claude/skills/azure-devops-batch/scripts

# Set ADO credentials
export AZURE_DEVOPS_ORG="your_org"
export AZURE_DEVOPS_PROJECT="your_project"
export AZURE_DEVOPS_PAT="your_pat_token_here"

# Run with command-line arguments
npx tsx fetch-complete-team-workitems.ts \
  --members "Member1,Member2,Member3,Member4" \
  --start-date 2025-07-01 \
  --end-date 2025-11-21 \
  --area-path "YourArea" \
  --output-dir ./data/analysis

# Or use environment variables for team configuration
export TEAM_MEMBERS="Member1,Member2,Member3,Member4"
export START_DATE="2025-07-01"
export END_DATE="2025-11-21"
export AREA_PATH="YourArea"
export OUTPUT_DIR="./data/analysis"

npx tsx fetch-complete-team-workitems.ts
```

**Parameters:**

| Parameter | Argument | Env Variable | Required | Description |
|-----------|----------|--------------|----------|-------------|
| Team Members | `--members "A,B,C"` | `TEAM_MEMBERS` | Yes | Comma-separated list of team member names |
| Start Date | `--start-date YYYY-MM-DD` | `START_DATE` | Yes | Analysis start date |
| End Date | `--end-date YYYY-MM-DD` | `END_DATE` | Yes | Analysis end date |
| Area Path | `--area-path "Path"` | `AREA_PATH` | No | ADO area path to filter (optional) |
| Output Dir | `--output-dir ./path` | `OUTPUT_DIR` | No | Output directory (default: `./data`) |

**Output Files:**

1. **`{OUTPUT_DIR}/complete_team_workitems.json`**
   - All items where team was ever assigned
   - Includes full assignment history
   - Metadata: `isCurrentlyAssigned`, `wasReassignedAway`

2. **`{OUTPUT_DIR}/collection_summary.json`**
   - Total items scanned
   - Team items found
   - Currently assigned vs reassigned away counts

**Advantages over original method:**

| Aspect | Original Method | Complete Method |
|--------|----------------|-----------------|
| Items captured | Currently assigned only | Currently + previously assigned |
| Reassignments | Missed | Captured with full history |
| Completeness | ~85-95% | 100% |
| API calls | ~10-20 | 500-2000 (more expensive) |
| Runtime | 2-5 minutes | 15-30 minutes |
| Data gap | Yes (underestimates work) | No |

**When to use:**
- ✅ Final analysis requiring complete accuracy
- ✅ When reassignment patterns are important
- ✅ Cost/time not constraints
- ✅ Need to defend results against scrutiny

**When to use original method:**
- ✅ Quick preliminary analysis
- ✅ Team has dedicated area path with good hygiene
- ✅ Limited API quota
- ✅ Reassignments are rare

---

## Phase 2: Data Validation

### Step 2.1: Basic Statistics

**Quick validation queries:**

```bash
# Month-by-month creation
jq -r '.[] | .createdDate[0:7]' data/july_november_2025/all_work_items_july_november_2025.json | sort | uniq -c

# Month-by-month closure
jq -r '.[] | select(.closedDate != null) | .closedDate[0:7]' data/july_november_2025/all_work_items_july_november_2025.json | sort | uniq -c

# State distribution
jq -r '.[] | .state' data/july_november_2025/all_work_items_july_november_2025.json | sort | uniq -c

# Bug analysis
jq -r '.[] | select(.workItemType == "Bug") | "\(.id) | \(.severity // "None") | \(.state)"' data/july_november_2025/all_work_items_july_november_2025.json
```

### Step 2.2: Data Quality Checks

**Check for missing critical fields:**

```bash
# Items without assigned user (should be 0)
jq '[.[] | select(.assignedTo == null or .assignedTo == "")] | length' data/july_november_2025/all_work_items_july_november_2025.json

# Items without creation date (should be 0)
jq '[.[] | select(.createdDate == null)] | length' data/july_november_2025/all_work_items_july_november_2025.json

# Items without state (should be 0)
jq '[.[] | select(.state == null or .state == "")] | length' data/july_november_2025/all_work_items_july_november_2025.json
```

**All checks should return 0. If not, investigate data collection issues.**

---

## Phase 3: Team Performance Analysis

### Step 3.1: Run Interactive Analysis (Recommended)

**Skill:** `team-performance-analysis`

**What it analyzes:**

**Base Metrics (All Work Items):**
1. **Cycle Time** - Time from creation to completion
2. **Estimation Accuracy** - Compare estimates vs actuals
3. **Work Item Age** - Age of incomplete items
4. **Work Patterns** - Creation vs completion patterns
5. **State Distribution** - Track state changes over time
6. **Reopened Items** - Rework/quality analysis

**Deep Metrics (Require Work Item History):**
7. **Time-in-State** - Cycle time breakdown by state, identifies bottlenecks
8. **Daily WIP** - Work in progress per person, context switching analysis
9. **Flow Efficiency** - Active time vs wait time ratio
10. **Sprint Analysis** - Velocity, unplanned work ratio, trends

**Prerequisites:**
1. Work items data (from azure-devops-batch skill)
2. Team members TOON file
3. **For deep metrics**: Work item history data (from fetch-work-item-history.ts)

**How to Run (Interactive Mode):**

```bash
cd ~/.claude/skills/team-performance-analysis/scripts

# Run with interactive prompts
npm run analyze
```

**The skill will prompt you for:**
- Data file location
- Team members file (TOON format)
- Date range (start/end)
- Which metrics to run (base only, or base + deep)
- Threshold values (age, variance)
- Output directory

**Note:** If work item history file exists, deep metrics are automatically enabled.

**How to Run (File-Based Config):**

```bash
cd ~/.claude/skills/team-performance-analysis/scripts

# Run with config file
npx tsx analyze-team-performance.ts \
  /path/to/team_members.toon \
  /path/to/analysis_config.toon \
  /path/to/work_items.json
```

**Output Files:**

**Base Metrics:**
- `analysis_results.json` - Complete structured data (all metrics)
- `cycle_time_summary.toon`
- `estimation_accuracy_summary.toon`
- `work_item_age_summary.toon`
- `work_patterns_summary.toon`
- `state_distribution_summary.toon`
- `reopened_items_summary.toon`

**Deep Metrics (if history available):**
- `time_in_state_summary.toon` - Bottleneck identification
- `daily_wip_summary.toon` - Context switching metrics
- `flow_efficiency_summary.toon` - Active vs wait time
- `sprint_analysis_summary.toon` - Sprint velocity and planning

**Insights Report:**
- `KEY_FINDINGS.md` - Comprehensive analysis with recommendations

**Key Metrics Produced:**

```json
{
  "metadata": {
    "analyzedAt": "2025-11-22T06:36:00Z",
    "dataSource": "data/july_november_2025/all_work_items_july_november_2025.json",
    "teamMembersCount": 4,
    "workItemsCount": 346,
    "dateRange": {
      "start": "2025-07-01",
      "end": "2025-11-22"
    }
  },
  "cycleTime": {
    "byMember": {
      "Jude Marco Bayot": {
        "avg": 14.6,
        "median": 8.0,
        "count": 43
      }
    },
    "byMonth": { ... },
    "byType": { ... }
  },
  "estimationAccuracy": {
    "byMember": {
      "Jude Marco Bayot": {
        "totalEstimate": 320.0,
        "totalActual": 340.0,
        "variancePct": 6.25,
        "itemCount": 45
      }
    }
  },
  "workItemAge": {
    "byMember": {
      "Jude Marco Bayot": {
        "count": 10,
        "avgAgeDays": 131.0,
        "maxAgeDays": 407,
        "itemsOverThreshold": 3
      }
    }
  },
  "workPatterns": {
    "creationVsCompletion": {
      "2025-10": {
        "created": 75,
        "completed": 80,
        "delta": 5
      }
    },
    "sizeDistribution": { ... }
  },
  "stateDistribution": {
    "byMember": { ... },
    "byMonth": { ... }
  },
  "reopenedItems": {
    "reworkCount": 0,
    "reworkRatePct": 0.0,
    "items": []
  },
  "timeInState": {
    "byMember": {
      "James Aaron Constantino": {
        "avgTimeInStates": {
          "Ready for Refinement": 253.0,
          "In Progress": 8.0
        },
        "bottleneckState": "Ready for Refinement",
        "bottleneckAvgDays": 253.0
      }
    }
  },
  "dailyWip": {
    "byMember": {
      "Christopher Reyes": {
        "avgWip": 30.4,
        "maxWip": 59,
        "daysOver3": 129,
        "daysOver5": 128
      }
    }
  },
  "flowEfficiency": {
    "byMember": {
      "James Aaron Constantino": {
        "avgEfficiencyPct": 14.6,
        "avgActiveTime": 7.6,
        "avgWaitTime": 109.4,
        "efficiencyRating": "Poor"
      }
    },
    "overall": {
      "avgEfficiencyPct": 14.3
    }
  },
  "sprintAnalysis": {
    "bySprint": {
      "Sprint 24": {
        "totalItems": 33,
        "completedItems": 1,
        "completionRate": 3.0,
        "unplannedRatio": 54.5
      }
    }
  }
}
```

**TOON Summary Output:**

In addition to JSON, the skill generates TOON-format summaries optimized for LLM consumption:

```toon
# cycle_time_summary.toon
[N]{member,avg_cycle_days,median_cycle_days,completed_count}:
  Jude Marco Bayot,14.6,8.0,43
  Erwin Biglang-awa,43.8,10.0,48
  Christopher Reyes,63.8,10.0,75
  James Aaron Constantino,51.0,5.0,96
```

### Step 3.2: Interpret Results

**Metrics Breakdown:**

#### 1. Cycle Time Analysis
- **By Team Member**: Average and median days from creation to completion
- **By Month**: Identify trends over time
- **By Work Item Type**: Compare Tasks vs Bugs vs PBIs

**Sample Results:**
```
Jude Marco Bayot:   Avg 14.6 days | Median 8.0 days  | 43 completed
Christopher Reyes:  Avg 63.8 days | Median 10.0 days | 75 completed
```

#### 2. Estimation Accuracy
- **Total Estimate vs Actual**: Hours estimated vs actually spent
- **Variance %**: Positive = over, negative = under
- **High Variance Items**: Items with >50% estimation error

**Sample Results:**
```
Jude Marco Bayot:
  Total Estimate: 320.0h | Total Actual: 340.0h
  Variance: +6.25% (slightly over-estimated)
  High variance items: 3
```

#### 3. Work Item Age
- **Incomplete Items**: Count of open/in-progress items
- **Average Age**: Days since creation
- **Over Threshold**: Items older than configured threshold (default 60 days)

**Sample Results:**
```
James Aaron Constantino:
  Incomplete: 18 items
  Avg age: 220.3 days
  Max age: 410 days
  Over 60-day threshold: 11 items
```

#### 4. Work Patterns
- **Creation vs Completion**: Monthly breakdown
- **Backlog Trend**: Growing or shrinking?
- **Size Distribution**: Tiny/Small/Medium/Large/XLarge

**Sample Results:**
```
2025-10: Created 75 | Completed 80 | Delta: +5 (backlog reduced)
2025-11: Created 47 | Completed 33 | Delta: -14 (backlog grew)
```

#### 5. State Distribution
- **By Team Member**: Done vs In Progress vs Other
- **By Month**: State changes over time

#### 6. Reopened Items
- **Rework Count**: Items reopened after being closed
- **Rework Rate %**: Percentage of total items

---

### Deep Metrics (Require Work Item History)

**Prerequisites:** Run `fetch-work-item-history.ts` from `azure-devops-batch` skill first to generate `all_work_item_updates.json`.

#### 7. Time-in-State Breakdown
- **What**: Cycle time broken down by state (New, Active, Resolved, etc.)
- **Identifies**: Which states are bottlenecks
- **Sample Result**:
  ```
  James Aaron Constantino:
    Bottleneck: Ready for Refinement (253 days avg)
    Items analyzed: 58
  ```
- **Insight**: Shows WHERE in the workflow items get stuck

#### 8. Daily WIP (Work in Progress)
- **What**: Day-by-day reconstruction of concurrent active items per person
- **Identifies**: Context switching load
- **Sample Result**:
  ```
  Christopher Reyes:
    Avg WIP: 30.4 items
    Max WIP: 59 items (Nov 20)
    Days >3 items: 129/142 (91%)
    Days >5 items: 128/142 (90%)
  ```
- **Insight**: High WIP (>3) indicates severe context switching (industry best: <3 concurrent items)
- **Research**: >3 concurrent tasks reduces productivity by 40-80% (Weinberg)

#### 9. Flow Efficiency
- **What**: `Active Working Time / Total Cycle Time`
- **Identifies**: How much time items spend working vs waiting
- **Sample Result**:
  ```
  Team Average: 14.3% efficiency
    Active time: 8 days
    Wait time: 44 days
    Rating: Poor (target: >25%)
  ```
- **Insight**: Low efficiency (<25%) means broken process, not poor productivity

#### 10. Sprint Analysis
- **What**: Velocity, completion rates, unplanned work ratio per sprint
- **Identifies**: Planning effectiveness, capacity issues, trends
- **Sample Result**:
  ```
  Sprint 24 (current):
    Total Items: 33
    Completed: 1 (3.0%)
    Unplanned Work: 54.5%

  Historical (Sprints 20-23):
    Avg Completion: 87% (excellent)
    Avg Unplanned: 17% (acceptable)
  ```
- **Insight**: Current sprint disrupted (not normal performance)

---

**Industry Benchmarks for Comparison:**

| Metric | ABC Team | Industry Avg | Industry Best | Assessment |
|--------|----------|--------------|---------------|------------|
| **Cycle Time** | 14-64 days | 7-10 days | <5 days | Mixed |
| **Rework Rate** | 0% | 5-10% | <2% | 🟢 **Excellent** |
| **Flow Efficiency** | **14.3%** | 25-30% | >40% | 🔴 **Poor** (process issue) |
| **WIP per Person** | **13-33** | 2-3 | 1-2 | 🔴 **Severe** (10x over) |
| **Sprint Completion** | 73-90% | 70-80% | >85% | 🟢 **Good** |
| **Unplanned Work** | 17-54% | <20% | <10% | 🟡 **Variable** |
| **Backlog Growth** | Mixed | Stable | Decreasing | 🟡 **Needs attention** |

**Key Questions to Answer:**
1. Are cycle times improving or degrading over time?
2. Is the backlog growing or shrinking month-over-month?
3. Are there items aging beyond acceptable thresholds?
4. Are estimations accurate (within 20-30% variance)?
5. Is there evidence of rework or quality issues?
6. **What is the context switching load?** (WIP analysis)
7. **Where are the workflow bottlenecks?** (Time-in-state)
8. **How much time is wasted waiting?** (Flow efficiency)
9. **Is sprint planning effective?** (Sprint analysis)

---

## Phase 4: Work Item History Analysis

### Step 4.1: Fetch Complete Update History

**Skill:** `azure-devops-batch`
**Script:** `fetch-work-item-history.ts`

**What it does:**
- Fetches ALL update records for each work item
- Captures field changes: assignments, states, estimates, sprints
- Analyzes patterns: reassignments, state transitions, estimation changes

**How to Run:**

```bash
cd ~/.claude/skills/azure-devops-batch/scripts

# Set environment variables
export AZURE_DEVOPS_ORG="bofaz"
export AZURE_DEVOPS_PROJECT="AAS"
export AZURE_DEVOPS_PAT="your_pat_here"

# Run history fetch
npx tsx fetch-work-item-history.ts
```

**Expected Runtime:** 10-20 minutes for 346 items (includes rate limiting)

**Output Files:**

1. **`data/july_november_2025/history_detailed/all_work_item_updates.json`**
   - Every update record for every work item
   - Size: 5,000-10,000 records
   - Format: Array of update objects

2. **`data/july_november_2025/history_detailed/change_analysis.json`**
   - Analyzed patterns from updates
   - Assignment changes, state transitions, estimation changes, sprint changes
   - Filtered views for Oct-Nov period
   - Reassignments from/to ABC team

**Key Patterns to Look For:**

1. **Assignment Changes:**
   ```json
   {
     "workItemId": 123456,
     "date": "2025-10-15",
     "from": "Christopher Reyes",
     "to": "John LaMontagne",
     "changedBy": "Manager Name",
     "rev": 15
   }
   ```

2. **State Transitions:**
   ```json
   {
     "workItemId": 123456,
     "date": "2025-10-15",
     "from": "Active",
     "to": "Resolved",
     "changedBy": "Christopher Reyes",
     "rev": 14
   }
   ```

3. **Estimation Changes:**
   ```json
   {
     "workItemId": 123456,
     "date": "2025-10-15",
     "field": "Custom.HourEstimate",
     "from": 8,
     "to": 12,
     "changedBy": "Manager Name",
     "rev": 10
   }
   ```

### Step 4.2: Analyze Reassignment Patterns

**Critical Analysis:**

```bash
# Count reassignments FROM ABC team
jq '[.details.reassignments_from_abc[] | select(.date >= "2025-10" and .date <= "2025-11")] | length' \
  data/july_november_2025/history_detailed/change_analysis.json

# Count reassignments TO ABC team
jq '[.details.reassignments_to_abc[] | select(.date >= "2025-10" and .date <= "2025-11")] | length' \
  data/july_november_2025/history_detailed/change_analysis.json

# Show specific reassignments
jq '.details.reassignments_from_abc[] | select(.date >= "2025-10")' \
  data/july_november_2025/history_detailed/change_analysis.json
```

**Important Note:** This analysis ONLY covers items already in the dataset (346 items). Items reassigned away BEFORE data collection won't appear here. See Phase 5 for gap analysis.

---

## Phase 5: Gap Analysis

### The Problem

Standard ADO queries filter by **current** assignment:
```sql
WHERE [System.AssignedTo] = 'Team Member'
```

This misses items that were:
- Assigned to team member
- Worked on by team member
- Completed/partially completed
- Reassigned to someone else
- Before query runs

### Step 5.1: Identify Known Missing Items

**Methods to discover missing items:**

1. **Manual Discovery (from context/complaints)**
   - Specific work item IDs mentioned in emails/complaints
   - Known projects/features worked on by team
   - Parent PBIs with child tasks

2. **Cross-reference with timesheets/logs**
   - If team tracks time externally
   - Meeting notes, sprint reviews
   - Git commits (if linked to work items)

3. **Stakeholder interviews**
   - Ask team members what they worked on
   - Review sprint planning docs
   - Check closed sprint reports

### Step 5.2: Add Known Missing Items

**Skill:** `azure-devops-batch`
**Script:** `add-known-missing-items.ts`

**Edit the script to add known IDs:**

```typescript
// Known items that were reassigned away
const KNOWN_MISSING_IDS = [
  2088194,  // ETF parent PBI - Christopher → John LaMontagne (Nov 11)
  // Add more IDs as discovered
];
```

**Run the script:**

```bash
cd ~/.claude/skills/azure-devops-batch/scripts

export AZURE_DEVOPS_ORG="bofaz"
export AZURE_DEVOPS_PROJECT="AAS"
export AZURE_DEVOPS_PAT="your_pat_here"

npx tsx add-known-missing-items.ts
```

**Output:**
- File: `data/july_november_2025/supplemental/known_missing_items.json`
- Contains full details + assignment history for each missing item

### Step 5.3: Document the Gap

**Create supplemental documentation:**

For each missing item, document:
1. Why it was missed (reassignment timeline)
2. ABC team involvement (dates, members)
3. Current status
4. Context (why it matters)

**Example:**
```json
{
  "id": 2088194,
  "title": "ETF Program PBI",
  "reason_missing": "Reassigned from Christopher to John on Nov 11, before Nov 21 query",
  "abc_involvement": {
    "start_date": "2025-10-03",
    "end_date": "2025-11-11",
    "members": ["Erwin Biglang-awa", "Christopher Reyes"],
    "days_worked": 39
  },
  "current_status": {
    "assignedTo": "John LaMontagne",
    "state": "3.2 - QA in Progress",
    "date": "2025-11-21"
  },
  "context": "Parent PBI for ETF program mentioned in VP complaint"
}
```

### Step 5.4: Impact Assessment

**Update your metrics to reflect the gap:**

```markdown
## Dataset Completeness

**Primary Dataset:** 346 work items
**Known Missing:** 1+ items (reassigned away before collection)
**Estimated Completeness:** 95-98% (conservative estimate)

**Impact on Metrics:**
- ✅ Bug density: Still valid (based on available items)
- ✅ Cycle time: Still valid (completed items)
- ⚠️ Work volume: UNDERESTIMATED (missing completed work)
- ⚠️ Completion rate: Likely HIGHER than reported
- ⚠️ Reassignments: Incomplete (at least 1 confirmed missing)

**Conclusion:** Data gap likely makes team look WORSE than reality.
```

---

## Phase 6: Report Generation

### Step 6.1: Create Forensic Analysis Report

**Template Structure:**

```markdown
# Forensic Analysis Report - ABC Team Performance

## Executive Summary
- Dataset: X items, Y update records, Z known missing items
- Analysis period: Date range
- Key findings: Bullet points
- Recommendation: Clear verdict

## Methodology
- Data sources
- Collection method
- Known limitations
- Confidence level

## Performance Metrics
### Completion Rates
- Monthly breakdown with charts
- Trend analysis
- Comparison to benchmarks

### Quality Metrics
- Bug density calculation
- Severity distribution
- Rework and reopened items
- QA rejection analysis

### Velocity & Cycle Time
- Items per month
- Days from creation to closure
- Trends over time

## Detailed Findings
### Claims vs Evidence
- For each complaint/claim
- Show supporting or contradicting data
- Add context and interpretation

### Special Investigations
- Specific work items (e.g., ETF program)
- Timeline reconstructions
- Assignment history analysis

## Gap Analysis
- What's missing from dataset
- Why it's missing
- Impact on conclusions
- Known missing items

## Conclusions
- Summary of findings
- Risk assessment
- Cost/benefit analysis
- Clear recommendation

## Appendices
- Full data files
- Scripts and code
- Methodology details
- Raw statistics
```

### Step 6.2: Generate Supporting Documents

**Create these files in `/docs/outcome/`:**

1. **Executive Action Summary**
   - What to do RIGHT NOW
   - Timeline with deadlines
   - Scripts for conversations
   - Strategic options

2. **Data Validation Report**
   - What's verified vs what's not
   - Data sources for each claim
   - Confidence levels
   - Gaps and limitations

3. **Data Collection Gap Analysis**
   - Complete explanation of the gap
   - Missing item details
   - Impact assessment
   - Recommendations

4. **Final Comprehensive Report**
   - Synthesis of all findings
   - Incorporates gap analysis
   - Full context and recommendations

---

## Known Limitations

### 1. Query Methodology Limitation

**Issue:** Standard WIQL queries filter by current assignment state.

**Impact:** Missing items reassigned away before data collection.

**Workaround:** Manual identification and addition of known missing items.

**Future Fix:** Two-phase collection:
1. Collect items currently assigned
2. Fetch update history for ALL items in project
3. Filter for team member involvement
4. Merge datasets

### 2. Time Tracking Limitation

**Issue:** ADO custom fields for time estimates may be NULL or not consistently used.

**Impact:** Cannot verify time-based claims (e.g., "123 hours of work").

**Workaround:** Focus on count-based metrics (completion rates, cycle time in days).

**Future Fix:** Integrate with timesheet system if available, or mandate time field population.

### 3. WIQL API Limitations

**Issue:** Certain WIQL queries return HTTP 415 errors:
- Queries with `ChangedBy` field
- Very broad date range queries without assignment filter

**Impact:** Cannot query "all items touched by team member" directly.

**Workaround:** Manual addition of known items, or fetch ALL items (expensive).

### 4. Parent-Child Relationship Gaps

**Issue:** Some work items show 0 children even when children exist.

**Possible Causes:**
- Children linked differently (related, not hierarchy)
- Children in different area path
- API doesn't include relations by default

**Workaround:** Query by tags, area path, or manually verify parent IDs.

---

## Troubleshooting

### Common Issues

#### Issue: HTTP 415 Errors from ADO API

**Symptoms:**
```
ADO API Error (415): Internal Error Occurred
```

**Causes:**
- WIQL syntax not supported
- Query too broad
- Content-type header issue

**Solutions:**
1. Simplify query (remove problematic fields like `ChangedBy`)
2. Add more restrictive filters (date range, area path)
3. Use direct REST endpoints instead of WIQL
4. Break into smaller queries

#### Issue: Timezone Errors in Python Script

**Symptoms:**
```
TypeError: can't subtract offset-naive and offset-aware datetimes
```

**Cause:** Mixing timezone-aware and naive datetime objects

**Fix:**
```python
from datetime import timezone
now = datetime.now(timezone.utc)  # Use timezone-aware datetime
```

#### Issue: Missing Data in Collection

**Symptoms:** Expected items not in dataset

**Diagnostic:**
```bash
# Check if specific work item was captured
jq '.[] | select(.id == 2088194)' data/july_november_2025/all_work_items_july_november_2025.json

# If returns nothing, item is missing
```

**Causes:**
1. Item not assigned to team member at query time (most common)
2. Item outside date range
3. API permission issues
4. Item in different project/area

**Solutions:**
1. Check assignment history in ADO web interface
2. Verify date filters
3. Manually add to supplemental dataset

#### Issue: Large Update History Fetch Times Out

**Symptoms:** Script hangs or times out after many items

**Solutions:**
1. Add rate limiting (already in script):
   ```typescript
   if (fetchedCount % 50 === 0) {
     await new Promise(resolve => setTimeout(resolve, 500));
   }
   ```
2. Process in batches (save progress periodically)
3. Increase timeout values
4. Run overnight for large datasets

---

## Best Practices

### 1. Version Control Everything

```bash
git add data/ docs/ scripts/
git commit -m "Analysis snapshot: $(date +%Y%m%d)"
git tag "analysis-v1-$(date +%Y%m%d)"
```

### 2. Document Assumptions

Create a `docs/ASSUMPTIONS.md` file:

```markdown
# Analysis Assumptions

## Team Composition
- 4 members (list names)
- Based in Philippines
- Worked full-time during analysis period

## Data Quality
- ADO is source of truth
- All work tracked in ADO
- Assignment field is accurate
- State transitions reflect reality

## Known Exceptions
- Item #2088194: Reassigned away Nov 11
- Time estimates: Not consistently populated
- [Add more as discovered]
```

### 3. Preserve Original Data

Never modify original data files:
```bash
# Keep original
cp data/all_work_items.json data/all_work_items.json.original

# Work on copies or create new files
python scripts/analyze.py > data/analyzed_results.json
```

### 4. Create Reproducible Scripts

Every script should:
- Accept environment variables for credentials
- Be idempotent (safe to run multiple times)
- Generate timestamped output
- Log progress and errors
- Have clear usage instructions

---

## Quick Start Checklist

For someone reproducing this analysis:

- [ ] Clone repository
- [ ] Install prerequisites (Node.js, Python, jq)
- [ ] Get ADO PAT token
- [ ] Set environment variables
- [ ] Run Phase 1: Data Collection
- [ ] Verify data (count, date range, completeness)
- [ ] Run Phase 2: Data Validation
- [ ] Run Phase 3: Deep Analysis
- [ ] Review results, check for anomalies
- [ ] Run Phase 4: Work Item History Analysis
- [ ] Run Phase 5: Gap Analysis (if missing items known)
- [ ] Generate Phase 6: Reports
- [ ] Cross-check findings with original claims
- [ ] Document conclusions and recommendations

---

## Contact & Support

**For questions about this methodology:**
- Review this document
- Check `/docs/outcome/` for example analyses
- Examine scripts for implementation details
- Refer to Azure DevOps REST API docs: https://learn.microsoft.com/en-us/rest/api/azure/devops/

**For reproducing in a new conversation:**
- Provide this methodology document
- Share the scripts directory
- Describe the context (team, date range, claims being investigated)
- Reference the data structure and expected outputs

---

## Version History

| Version | Date | Changes |
|---------|------|---------|
| 1.0 | 2025-11-22 | Initial methodology documentation |
| 2.0 | 2025-11-22 | Refactored to skill-based architecture, added interactive mode, 6 comprehensive metrics |

---

**This methodology was developed and validated during the ABC Team Performance Analysis (July-November 2025). It successfully analyzed 346+ work items, 5,592 update records, and identified critical data collection gaps that strengthened the team's performance case.**

## Architecture Update (v2.0)

**November 22, 2025**: The analysis toolkit was refactored from standalone scripts to reusable Claude Code skills:

### Key Improvements

1. **Zero Script Proliferation**
   - All scripts moved to `~/.claude/skills/`
   - Reusable across projects
   - No hardcoded values

2. **Interactive Configuration**
   - Default mode: Interactive prompts for parameters
   - Optional mode: File-based config for automation
   - TOON format for team member list (static reference)

3. **Comprehensive Metrics**
   - **10 total metrics** (6 base + 4 deep)
   - Base: Cycle time, estimation, age, patterns, states, rework
   - Deep: Time-in-state, daily WIP, flow efficiency, sprint analysis
   - Dual output: JSON (structured) + TOON (LLM-friendly)
   - Automatic deep metrics when history data available

4. **Skills Architecture**
   - `azure-devops-batch`: Data collection from ADO
   - `team-performance-analysis`: Metrics calculation
   - Type-safe TypeScript throughout
   - Better performance than Python scripts

### Migration from v1.0

**Old approach:**
```bash
# Edit hardcoded scripts
vim scripts/analyze_existing_data_deep.py

# Run Python scripts
python scripts/analyze_existing_data_deep.py
```

**New approach:**
```bash
# Run with interactive prompts
cd ~/.claude/skills/team-performance-analysis/scripts
npm run analyze
```

**Benefits:**
- ✅ No file editing between runs
- ✅ Reusable across teams/projects
- ✅ 10 comprehensive metrics (6 base + 4 deep)
- ✅ Identifies systemic issues (WIP, flow efficiency, bottlenecks)
- ✅ Better error handling
- ✅ Easier to maintain and extend
- ✅ Auto-generates insights report

**Critical Metrics Added:**
- **Daily WIP**: Reveals context switching load (ABC team: 10x industry best practice)
- **Flow Efficiency**: Shows items wait 85% of time (vs 25-40% target)
- **Time-in-State**: Identifies "Ready for Refinement" as 253-day bottleneck
- **Sprint Analysis**: Shows Sprint 24 disruption (3% vs 85% historical completion)
