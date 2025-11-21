# Quick Reference Guide - ABC Team Analysis Reproduction

**For detailed methodology, see [METHODOLOGY.md](./METHODOLOGY.md)**

This is a condensed, copy-paste-ready guide for reproducing the analysis quickly.

---

## Setup (5 minutes)

```bash
# Clone or navigate to project
cd /path/to/analyze_aas_backlog

# Set environment variables (replace with your values)
export AZURE_DEVOPS_ORG="bofaz"
export AZURE_DEVOPS_PROJECT="AAS"
export AZURE_DEVOPS_PAT="your_pat_token_here"

# Verify prerequisites
node --version   # Should be 16+
python3 --version  # Should be 3.8+
jq --version     # Should be installed
```

---

## Data Collection

### Option A: Quick Collection (10-15 minutes) - Current assignments only

```bash
# Collect work items currently assigned to team
./scripts/fetch_july_november_comprehensive.sh

# Verify collection
echo "Total items collected:"
jq 'length' data/july_november_2025/all_work_items_july_november_2025.json

echo -e "\nBreakdown by team member:"
jq -r '.[] | .assignedTo' data/july_november_2025/all_work_items_july_november_2025.json | sort | uniq -c

echo -e "\nDate range:"
echo "First: $(jq -r '.[] | .createdDate' data/july_november_2025/all_work_items_july_november_2025.json | sort | head -1)"
echo "Last: $(jq -r '.[] | .createdDate' data/july_november_2025/all_work_items_july_november_2025.json | sort | tail -1)"
```

**Expected Results:**
- 300-400 items total
- Each team member has items
- Date range covers July-November 2025

**⚠️ Limitation:** Misses items reassigned away before collection date

### Option B: Complete Collection (20-30 minutes) - RECOMMENDED for final analysis

```bash
# Use complete collection method (captures reassignments)
cd ~/.claude/skills/azure-devops-batch

# Run with command-line arguments
npx tsx scripts/fetch-complete-team-workitems.ts \
  --members "John Doe,Jane Smith,Bob Wilson,Alice Johnson" \
  --start-date 2025-07-01 \
  --end-date 2025-11-21 \
  --area-path "AAS" \
  --output-dir ./data/july_november_2025

# Or use environment variables
export TEAM_MEMBERS="John Doe,Jane Smith,Bob Wilson,Alice Johnson"
export START_DATE="2025-07-01"
export END_DATE="2025-11-21"
export AREA_PATH="AAS"
export OUTPUT_DIR="./data/july_november_2025"

npx tsx scripts/fetch-complete-team-workitems.ts

# Verify collection
cd /path/to/analyze_aas_backlog
echo "Total items with team involvement:"
jq '.summary.team_items_found' data/july_november_2025/collection_summary.json

echo "Currently assigned:"
jq '.summary.currently_assigned' data/july_november_2025/collection_summary.json

echo "Reassigned away:"
jq '.summary.reassigned_away' data/july_november_2025/collection_summary.json
```

**Expected Results:**
- Higher total than Option A (includes reassigned items)
- Breakdown of currently assigned vs reassigned away
- Complete assignment history for each item

**✅ Advantage:** No data gaps, captures complete work history

---

## Analysis (15-20 minutes)

```bash
# Step 3: Run deep analysis
python3 scripts/analyze_existing_data_deep.py

# Output will be in:
# data/july_november_2025/deep_analysis/deep_analysis_results.json

# Step 4: View key metrics
cat data/july_november_2025/deep_analysis/deep_analysis_results.json | jq '{
  july_completion: .monthly_completion."2025-07".completion_rate,
  august_completion: .monthly_completion."2025-08".completion_rate,
  bug_density: .bug_analysis.bug_density,
  median_cycle_time: .cycle_time_analysis.overall.median_days,
  qa_rejection_rate: .qa_rejection_analysis.rejection_rate
}'
```

**Expected Key Metrics:**
- July completion: ~0.96 (96%)
- August completion: ~0.90 (90%)
- Bug density: ~0.08 (8%)
- Median cycle time: 5-8 days
- QA rejection: ~0.03 (3%)

---

## Work Item History (10-20 minutes)

```bash
# Step 5: Fetch update history
cd ~/.claude/skills/azure-devops-batch
npx tsx scripts/fetch-work-item-history.ts

# Wait for completion (shows progress every 20 items)
# Output will be in: data/july_november_2025/history_detailed/

# Step 6: View reassignment summary
cd /path/to/analyze_aas_backlog
cat data/july_november_2025/history_detailed/change_analysis.json | jq '{
  total_assignment_changes: .summary.assignment_changes,
  oct_nov_assignments: .october_november.assignment_changes,
  reassignments_from_abc: .october_november.reassignments_from_abc,
  reassignments_to_abc: .october_november.reassignments_to_abc
}'
```

---

## Gap Analysis (5-10 minutes)

```bash
# Step 7: Check for known missing items
# Edit script if you have specific IDs to add
cd ~/.claude/skills/azure-devops-batch

# Edit the KNOWN_MISSING_IDS array in:
# scripts/add-known-missing-items.ts

# Then run:
npx tsx scripts/add-known-missing-items.ts

# Output will be in:
# data/july_november_2025/supplemental/known_missing_items.json
```

**Common missing items to check:**
- Parent PBIs mentioned in complaints
- Items from specific projects/features
- Items mentioned in emails/meetings

---

## Quick Validation Commands

```bash
# Monthly creation/completion
jq -r '.[] | .createdDate[0:7]' data/july_november_2025/all_work_items_july_november_2025.json | sort | uniq -c
jq -r '.[] | select(.closedDate != null) | .closedDate[0:7]' data/july_november_2025/all_work_items_july_november_2025.json | sort | uniq -c

# Bug analysis
jq '[.[] | select(.workItemType == "Bug")] | length' data/july_november_2025/all_work_items_july_november_2025.json
jq '[.[] | select(.workItemType == "Bug" and .severity == "1 - Critical")] | length' data/july_november_2025/all_work_items_july_november_2025.json

# Rework rate (reopened items)
jq '[.[] | select(.state == "Active" or .state == "New") | select(.closedDate != null)] | length' data/july_november_2025/all_work_items_july_november_2025.json

# Sprint completion
jq -r '.[] | .iterationPath' data/july_november_2025/all_work_items_july_november_2025.json | sort | uniq -c

# Average cycle time (closed items)
jq -r '.[] | select(.closedDate != null and .createdDate != null) |
  (((.closedDate | fromdateiso8601) - (.createdDate | fromdateiso8601)) / 86400) | floor' \
  data/july_november_2025/all_work_items_july_november_2025.json | \
  awk '{sum+=$1; n++} END {if (n>0) print "Average:", sum/n, "days"; else print "No data"}'
```

---

## Investigation Checklist

When analyzing performance complaints:

### 1. Verify Time Period Claims
- [ ] What date range do complaints reference?
- [ ] Pull data for that exact period + context (1-2 months before/after)
- [ ] Check if "since July/August" means start or end of those months

### 2. Check Completion Rates
- [ ] Monthly items created vs completed
- [ ] Calculate completion percentage
- [ ] Compare to industry benchmark (70-80%)
- [ ] Look for trends (improving, declining, stable)

### 3. Assess Quality
- [ ] Total bugs vs total items (bug density)
- [ ] Bug severity distribution
- [ ] Reopened/reworked items (rework rate)
- [ ] QA rejection rate
- [ ] Compare all to industry benchmarks

### 4. Analyze Cycle Time
- [ ] Time from creation to closure
- [ ] Median and P75 (75th percentile)
- [ ] Compare to industry benchmark (7-10 days)
- [ ] Check if cycle time is increasing (bad sign)

### 5. Investigate Specific Claims
For each complaint:
- [ ] Find relevant work items
- [ ] Check assignment history
- [ ] Review state transitions
- [ ] Look at dates/timeline
- [ ] Determine: Supported by data? Contradicted? Need more context?

### 6. Identify Data Gaps
- [ ] Are there items mentioned but not in dataset?
- [ ] Check if items were reassigned away
- [ ] Manually fetch missing items by ID
- [ ] Document why they were missed
- [ ] Assess impact on conclusions

### 7. Context Matters
- [ ] Workload changes (did volume spike?)
- [ ] Team changes (people leaving/joining?)
- [ ] Process changes (new tools, new methodology?)
- [ ] External factors (dependencies, blockers?)

---

## Common Patterns to Watch For

### Red Flags (Real Performance Issues)
- ✅ Completion rates declining over time
- ✅ Cycle time increasing consistently
- ✅ Bug density above 20%
- ✅ High rework rate (>10%)
- ✅ Lots of critical/high severity bugs

### Green Flags (Good Performance)
- ✅ Completion rates >80%
- ✅ Cycle time <10 days
- ✅ Bug density <15%
- ✅ Low/zero rework rate
- ✅ Few critical bugs

### Misleading Indicators
- ⚠️ "Missed sprint deadlines" - Could be overcommitment, not underperformance
- ⚠️ "Late deliveries" - Check if workload increased
- ⚠️ "Quality issues" - Check severity and frequency vs industry norms
- ⚠️ "Estimation problems" - Check if time tracking is even used

---

## Troubleshooting Quick Fixes

### Python datetime error
```python
# In analyze_existing_data_deep.py, change:
now = datetime.now()
# To:
from datetime import timezone
now = datetime.now(timezone.utc)
```

### ADO API 415 errors
- Simplify WIQL query (remove complex filters)
- Query smaller date ranges
- Use manual ID fetching instead
- Check API permissions

### Missing items in dataset
```bash
# Check if specific item exists
jq '.[] | select(.id == 2088194)' data/july_november_2025/all_work_items_july_november_2025.json

# If nothing returns, item is missing
# Manually add to supplemental dataset
```

### Rate limit errors
```typescript
// In TypeScript scripts, add delays:
if (fetchedCount % 50 === 0) {
  await new Promise(resolve => setTimeout(resolve, 1000)); // Increase delay
}
```

---

## Key Files Reference

| File | Purpose | When to Use |
|------|---------|-------------|
| `scripts/fetch_july_november_comprehensive.sh` | Initial data collection | Start of analysis |
| `scripts/analyze_existing_data_deep.py` | Calculate metrics | After collection |
| `.claude/skills/azure-devops-batch/scripts/fetch-work-item-history.ts` | Get update history | For reassignment analysis |
| `.claude/skills/azure-devops-batch/scripts/add-known-missing-items.ts` | Add missing items | When gaps found |
| `data/july_november_2025/all_work_items_july_november_2025.json` | Primary dataset | All queries |
| `data/july_november_2025/deep_analysis/deep_analysis_results.json` | Analyzed metrics | Reporting |
| `data/july_november_2025/history_detailed/change_analysis.json` | Update patterns | Reassignment analysis |
| `data/july_november_2025/supplemental/known_missing_items.json` | Missing items | Gap documentation |

---

## One-Command Summary

```bash
# Run everything (takes 30-45 minutes)
./scripts/fetch_july_november_comprehensive.sh && \
python3 scripts/analyze_existing_data_deep.py && \
cd ~/.claude/skills/azure-devops-batch && \
npx tsx scripts/fetch-work-item-history.ts && \
cd - && \
echo "Analysis complete! Check data/july_november_2025/ for results"
```

---

## Interpreting Results for Non-Technical Stakeholders

### How to Present Findings

**Good Performance:**
> "The team completed 96% of their work in July, compared to an industry average of 70-80%. Their bug rate is 8.4%, while the industry average is 15-20%. They're performing in the top quartile on all key metrics."

**Process Issues:**
> "The team is overcommitted by 60-70% each sprint. They're assigned 100 items but can realistically complete 60. This creates 'missed deadlines' but the work IS getting done - just not in the originally planned sprint. This is a planning issue, not a performance issue."

**Data Gaps:**
> "Our analysis covers 346 work items. We discovered that items completed by the team then reassigned to others aren't captured in this count, which means their actual performance is likely better than what we're reporting."

**Contextualized Claims:**
> "The complaint mentions 'this week's' ETF issues. We found the ETF work item was assigned to the team Oct 3-Nov 11, then reassigned to another developer on Nov 11. The complaint was sent Nov 14 - 3 days after reassignment. This means any issues found Nov 11-14 occurred after the team's involvement."

---

## Red Flags in Claims vs Data

Watch for these discrepancies:

| Claim | Data Check | Red Flag If... |
|-------|------------|----------------|
| "Poor performance since July" | Check July metrics | July shows BEST performance |
| "Quality problems" | Check bug density | Bug rate is top quartile |
| "Missed deadlines" | Check completion rates | Work IS getting done, just different sprint |
| "All must be replaced" | Check cost/benefit | No performance justification + huge cost |
| "Issues this week" | Check timeline | Issues occurred AFTER team involvement |

---

## Next Steps After Analysis

1. **Create Executive Summary (1 page)**
   - Key metrics vs benchmarks
   - Findings for each claim
   - Recommendation with cost/benefit
   - Action timeline

2. **Prepare Supporting Documents**
   - Full forensic analysis (detailed)
   - Data validation report (what's verified)
   - Gap analysis (what's missing)
   - Cost comparison (fix vs replace)

3. **Identify Stakeholders**
   - HR (for process, legal compliance)
   - Manager/VP (presenting data)
   - Team (keeping informed)
   - Finance (cost implications)

4. **Plan Conversations**
   - HR: Today or tomorrow
   - Manager/VP: Within 7-10 days
   - Team: After decisions made
   - Follow-up: 21 days if no response

---

**For complete methodology details, see [METHODOLOGY.md](./METHODOLOGY.md)**

**For analysis results, see `/docs/outcome/` directory**

**Last Updated:** November 22, 2025
