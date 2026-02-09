# Instructions: Run July-November Data Collection

## Step 1: Set Environment Variables

In your terminal, export these environment variables:

```bash
export AZURE_DEVOPS_ORG="bofaz"
export AZURE_DEVOPS_PROJECT="AAS"
export AZURE_DEVOPS_PAT="your-personal-access-token-here"
```

Replace `your-personal-access-token-here` with your actual Azure DevOps PAT.

## Step 2: Run the Data Collection Script

```bash
cd /Users/axos-agallentes/.claude/skills/azure-devops-batch/scripts
npx tsx fetch-july-november-forensic.ts
```

## What the Script Does

The script will:
1. **Query work items** for all 4 ABC team members (Jude, Christopher, James Aaron, Erwin)
2. **Download full details** including all fields, comments, relations
3. **Fetch related bugs** created in the same timeframe
4. **Generate summary statistics** by month, member, type, state
5. **Save everything** to `/Users/axos-agallentes/git/analyze_aas_backlog/data/july_november_2025/`

## Output Files

After completion, you'll have:

```
data/july_november_2025/
├── all_work_items_july_november_2025.json  (All work items combined)
├── bugs_incidents_full.json                 (All bugs/incidents)
├── collection_summary.json                  (Statistics)
└── individual/
    ├── jude_marco_bayot_work_items_full.json
    ├── erwin_biglangawa_work_items_full.json
    ├── christopher_reyes_work_items_full.json
    └── james_aaron_constantino_work_items_full.json
```

## Expected Duration

- Small dataset (<1000 items): 2-5 minutes
- Medium dataset (1000-5000 items): 5-15 minutes
- Large dataset (>5000 items): 15-30 minutes

## Troubleshooting

**If you get "Missing required environment variables":**
- Make sure you exported all 3 variables in the SAME terminal where you run the script

**If you get authentication errors:**
- Verify your PAT is valid and has "Work Items (Read)" permissions
- Check if the PAT has expired

**If the script hangs:**
- It's likely processing a large batch - wait for progress messages
- Each month is processed separately, so you'll see progress updates

## Next Steps

Once the data is downloaded, I'll analyze it for:
- July-August critical incidents
- ETF program timeline reconstruction
- Month-by-month performance trends
- Root cause analysis for the complaints

## Alternative: Use Existing Data

If you prefer not to download new data, I can work with the existing data in the `abcteam-metrics` project which already has August-November data. We would just be missing July.
