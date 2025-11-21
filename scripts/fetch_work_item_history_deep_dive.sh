#!/bin/bash
set -e

# Work Item History Deep Dive - Forensic Analysis
# Fetches comprehensive update history for all work items to validate assumptions
# Focus: State transitions, reassignments, estimation changes, sprint moves

ORGANIZATION="bofaz"
PROJECT="AAS"
DATA_DIR="data/july_november_2025"
HISTORY_DIR="$DATA_DIR/history_analysis"

# Check for PAT
if [ -z "$AZDO_PAT" ]; then
  echo "❌ Error: AZDO_PAT environment variable not set"
  echo ""
  echo "Please set it with:"
  echo "  export AZDO_PAT='your-personal-access-token'"
  echo ""
  exit 1
fi

# Create output directories
mkdir -p "$HISTORY_DIR"
mkdir -p "$HISTORY_DIR/updates"
mkdir -p "$HISTORY_DIR/revisions"
mkdir -p "$HISTORY_DIR/comments"

echo "============================================================"
echo "🔍 WORK ITEM HISTORY DEEP DIVE - FORENSIC ANALYSIS"
echo "============================================================"
echo "Organization: $ORGANIZATION"
echo "Project: $PROJECT"
echo "Data Source: $DATA_DIR/all_work_items_july_november_2025.json"
echo "Output: $HISTORY_DIR"
echo "============================================================"
echo ""

# Extract all work item IDs
echo "📋 Phase 1: Extracting Work Item IDs"
echo "-----------------------------------------------------------"

WORK_ITEMS_FILE="$DATA_DIR/all_work_items_july_november_2025.json"
if [ ! -f "$WORK_ITEMS_FILE" ]; then
  echo "❌ Error: Work items file not found: $WORK_ITEMS_FILE"
  exit 1
fi

ALL_IDS_FILE="$HISTORY_DIR/all_work_item_ids.txt"
jq -r '.[].id' "$WORK_ITEMS_FILE" | sort -n > "$ALL_IDS_FILE"

TOTAL_ITEMS=$(wc -l < "$ALL_IDS_FILE" | xargs)
echo "   ✓ Extracted $TOTAL_ITEMS work item IDs"
echo ""

# Phase 2: Fetch Work Item Updates (all revisions)
echo "📝 Phase 2: Fetching Work Item Updates (All Revisions)"
echo "-----------------------------------------------------------"
echo "   This captures EVERY change to work items including:"
echo "   • State transitions (New → In Progress → Done)"
echo "   • Assignment changes (reassignments)"
echo "   • Sprint/Iteration changes"
echo "   • Estimation changes (Original Estimate, Completed Work, Remaining Work)"
echo "   • Field value changes over time"
echo ""

python3 - <<'PYSCRIPT'
import json
import subprocess
import os
import sys
import time
from datetime import datetime

history_dir = os.environ.get('HISTORY_DIR', 'data/july_november_2025/history_analysis')
org = os.environ.get('ORGANIZATION', 'bofaz')
project = os.environ.get('PROJECT', 'AAS')
pat = os.environ['AZDO_PAT']

# Load work item IDs
with open(f"{history_dir}/all_work_item_ids.txt", 'r') as f:
    ids = [int(line.strip()) for line in f if line.strip()]

print(f"   Processing {len(ids)} work items...")
print(f"   Fetching update history for each item...")
print("")

all_updates = []
error_count = 0
success_count = 0

for idx, work_item_id in enumerate(ids, 1):
    if idx % 20 == 0:
        print(f"   Progress: {idx}/{len(ids)} ({idx/len(ids)*100:.1f}%)")

    # Fetch updates for this work item
    # Updates API returns all revisions/changes made to the work item
    url = f"https://dev.azure.com/{org}/{project}/_apis/wit/workitems/{work_item_id}/updates?api-version=7.1"

    result = subprocess.run([
        'curl', '-sS', '-u', f':{pat}',
        url
    ], capture_output=True, text=True)

    if result.returncode != 0:
        error_count += 1
        print(f"   ❌ Error fetching updates for WI {work_item_id}: {result.stderr}", file=sys.stderr)
        continue

    try:
        data = json.loads(result.stdout)
        updates = data.get('value', [])

        for update in updates:
            update['workItemId'] = work_item_id
            all_updates.append(update)

        success_count += 1

        # Rate limiting - be nice to the API
        if idx % 50 == 0:
            time.sleep(0.5)

    except json.JSONDecodeError as e:
        error_count += 1
        print(f"   ❌ JSON parse error for WI {work_item_id}: {e}", file=sys.stderr)

print("")
print(f"   ✓ Fetched updates for {success_count} work items")
print(f"   ✓ Total update records: {len(all_updates)}")
if error_count > 0:
    print(f"   ⚠️  Errors: {error_count}")

# Save all updates
output_file = f"{history_dir}/all_work_item_updates.json"
with open(output_file, 'w') as f:
    json.dump(all_updates, f, indent=2)

print(f"   💾 Saved to: {output_file}")
print("")

# Generate quick statistics
print("   📊 Quick Statistics:")

# Count state transitions
state_changes = sum(1 for u in all_updates if 'fields' in u and 'System.State' in u.get('fields', {}))
print(f"      • State transitions: {state_changes}")

# Count assignment changes
assignment_changes = sum(1 for u in all_updates if 'fields' in u and 'System.AssignedTo' in u.get('fields', {}))
print(f"      • Assignment changes: {assignment_changes}")

# Count iteration/sprint changes
iteration_changes = sum(1 for u in all_updates if 'fields' in u and 'System.IterationPath' in u.get('fields', {}))
print(f"      • Sprint/Iteration changes: {iteration_changes}")

# Count estimation changes
estimation_changes = sum(1 for u in all_updates if 'fields' in u and any(
    field in u.get('fields', {}) for field in ['Microsoft.VSTS.Scheduling.OriginalEstimate',
                                                'Microsoft.VSTS.Scheduling.RemainingWork',
                                                'Microsoft.VSTS.Scheduling.CompletedWork']
))
print(f"      • Estimation changes: {estimation_changes}")

PYSCRIPT

echo ""

# Phase 3: Analyze ETF Program (PBI #2088194) specifically
echo "🔍 Phase 3: ETF Program (PBI #2088194) Deep Dive"
echo "-----------------------------------------------------------"
echo "   Analyzing the specific work item mentioned in allegations..."
echo ""

python3 - <<'PYSCRIPT'
import json
import subprocess
import os

history_dir = os.environ.get('HISTORY_DIR', 'data/july_november_2025/history_analysis')
org = os.environ.get('ORGANIZATION', 'bofaz')
project = os.environ.get('PROJECT', 'AAS')
pat = os.environ['AZDO_PAT']

# Search for ETF-related work items
print("   🔍 Searching for ETF Program work items (PBI #2088194)...")

wiql_query = """
SELECT [System.Id], [System.Title], [System.State], [System.AssignedTo],
       [System.CreatedDate], [System.ChangedDate], [System.IterationPath]
FROM WorkItems
WHERE [System.Id] = 2088194
   OR [System.Parent] = 2088194
   OR [System.Title] CONTAINS 'ETF'
   OR [System.Title] CONTAINS '2088194'
ORDER BY [System.CreatedDate] DESC
"""

wiql_body = json.dumps({"query": wiql_query})

result = subprocess.run([
    'curl', '-sS', '-u', f':{pat}',
    '-H', 'Content-Type: application/json',
    '-d', wiql_body,
    f'https://dev.azure.com/{org}/{project}/_apis/wit/wiql?api-version=7.1'
], capture_output=True, text=True)

if result.returncode == 0:
    data = json.loads(result.stdout)
    etf_ids = [item['id'] for item in data.get('workItems', [])]

    print(f"   ✓ Found {len(etf_ids)} ETF-related work items")

    if etf_ids:
        # Fetch full details with all revisions
        for etf_id in etf_ids:
            print(f"   📋 Fetching full history for WI #{etf_id}...")

            # Get revisions
            rev_url = f"https://dev.azure.com/{org}/{project}/_apis/wit/workitems/{etf_id}/revisions?api-version=7.1"
            rev_result = subprocess.run([
                'curl', '-sS', '-u', f':{pat}',
                rev_url
            ], capture_output=True, text=True)

            if rev_result.returncode == 0:
                rev_data = json.loads(rev_result.stdout)
                revisions = rev_data.get('value', [])

                output_file = f"{history_dir}/revisions/etf_wi_{etf_id}_revisions.json"
                with open(output_file, 'w') as f:
                    json.dump(revisions, f, indent=2)

                print(f"      ✓ Saved {len(revisions)} revisions")

                # Analyze key events
                for rev in revisions:
                    rev_num = rev.get('rev', '?')
                    changed_date = rev.get('fields', {}).get('System.ChangedDate', 'Unknown')
                    changed_by = rev.get('fields', {}).get('System.ChangedBy', {})
                    if isinstance(changed_by, dict):
                        changed_by = changed_by.get('displayName', 'Unknown')

                    assigned_to = rev.get('fields', {}).get('System.AssignedTo', {})
                    if isinstance(assigned_to, dict):
                        assigned_to = assigned_to.get('displayName', 'Unknown')

                    state = rev.get('fields', {}).get('System.State', 'Unknown')

                    print(f"         Rev {rev_num}: {changed_date[:10]} | {changed_by} | Assigned: {assigned_to} | State: {state}")

        # Save ETF IDs list
        with open(f"{history_dir}/etf_work_item_ids.txt", 'w') as f:
            for etf_id in etf_ids:
                f.write(f"{etf_id}\n")
    else:
        print("   ⚠️  No ETF work items found!")
else:
    print(f"   ❌ Error querying ETF items: {result.stderr}")

PYSCRIPT

echo ""

# Phase 4: Analyze Reassignments During October-November
echo "🔄 Phase 4: Assignment Change Analysis (October-November)"
echo "-----------------------------------------------------------"
echo "   Investigating if work was reassigned from ABC team..."
echo ""

python3 - <<'PYSCRIPT'
import json
from datetime import datetime
from collections import defaultdict

history_dir = 'data/july_november_2025/history_analysis'

# Load all updates
with open(f"{history_dir}/all_work_item_updates.json", 'r') as f:
    all_updates = json.load(f)

print("   Analyzing assignment changes...")

# ABC team members
abc_team = {
    'Jude Marco Bayot',
    'Christopher Reyes',
    'James Aaron Constantino',
    'Erwin Biglang-awa'
}

# Track assignment changes
assignment_changes = []

for update in all_updates:
    if 'fields' not in update:
        continue

    fields = update.get('fields', {})

    if 'System.AssignedTo' in fields:
        work_item_id = update['workItemId']
        revised_date = update.get('revisedDate', '')
        changed_by = update.get('revisedBy', {})
        if isinstance(changed_by, dict):
            changed_by = changed_by.get('displayName', 'Unknown')

        assigned_to_field = fields['System.AssignedTo']
        old_value = assigned_to_field.get('oldValue', '')
        new_value = assigned_to_field.get('newValue', '')

        # Extract names from potential complex objects
        if isinstance(old_value, dict):
            old_value = old_value.get('displayName', str(old_value))
        if isinstance(new_value, dict):
            new_value = new_value.get('displayName', str(new_value))

        assignment_changes.append({
            'workItemId': work_item_id,
            'date': revised_date,
            'changedBy': changed_by,
            'from': old_value,
            'to': new_value
        })

print(f"   ✓ Found {len(assignment_changes)} total assignment changes")
print("")

# Filter for October-November changes
october_november_changes = [
    c for c in assignment_changes
    if c['date'].startswith('2025-10') or c['date'].startswith('2025-11')
]

print(f"   📅 Assignment changes in October-November: {len(october_november_changes)}")
print("")

# Check for reassignments FROM ABC team TO others
reassignments_from_abc = [
    c for c in october_november_changes
    if any(member in str(c['from']) for member in abc_team) and
       not any(member in str(c['to']) for member in abc_team)
]

print(f"   🚨 Reassignments FROM ABC team to others: {len(reassignments_from_abc)}")
if reassignments_from_abc:
    print("")
    print("   Details:")
    for change in reassignments_from_abc[:20]:  # Show first 20
        print(f"      • WI #{change['workItemId']}: {change['date'][:10]}")
        print(f"        From: {change['from']}")
        print(f"        To: {change['to']}")
        print(f"        Changed by: {change['changedBy']}")
        print("")

# Check for reassignments TO ABC team
reassignments_to_abc = [
    c for c in october_november_changes
    if any(member in str(c['to']) for member in abc_team) and
       not any(member in str(c['from']) for member in abc_team) and
       c['from']  # Not initial assignments
]

print(f"   📥 Reassignments TO ABC team from others: {len(reassignments_to_abc)}")
if reassignments_to_abc:
    print("")
    print("   Details:")
    for change in reassignments_to_abc[:20]:
        print(f"      • WI #{change['workItemId']}: {change['date'][:10]}")
        print(f"        From: {change['from']}")
        print(f"        To: {change['to']}")
        print(f"        Changed by: {change['changedBy']}")
        print("")

# Save assignment changes analysis
output = {
    'total_assignment_changes': len(assignment_changes),
    'october_november_changes': len(october_november_changes),
    'reassignments_from_abc_team': len(reassignments_from_abc),
    'reassignments_to_abc_team': len(reassignments_to_abc),
    'from_abc_details': reassignments_from_abc,
    'to_abc_details': reassignments_to_abc
}

with open(f"{history_dir}/assignment_changes_analysis.json", 'w') as f:
    json.dump(output, f, indent=2)

print("   💾 Saved detailed analysis to: assignment_changes_analysis.json")

PYSCRIPT

echo ""

# Phase 5: Sprint Completion Analysis
echo "📊 Phase 5: Sprint Completion Pattern Analysis"
echo "-----------------------------------------------------------"
echo "   Analyzing when work items were completed vs sprint planned..."
echo ""

python3 - <<'PYSCRIPT'
import json
from datetime import datetime
from collections import defaultdict

history_dir = 'data/july_november_2025/history_analysis'
data_dir = 'data/july_november_2025'

# Load all work items
with open(f"{data_dir}/all_work_items_july_november_2025.json", 'r') as f:
    work_items = json.load(f)

# Load all updates
with open(f"{history_dir}/all_work_item_updates.json", 'r') as f:
    all_updates = json.load(f)

print("   Analyzing sprint completion patterns...")

# Track when items were marked as Done
completion_events = []

for update in all_updates:
    if 'fields' not in update:
        continue

    fields = update.get('fields', {})

    # Check if state changed to Done/Closed
    if 'System.State' in fields:
        state_change = fields['System.State']
        new_state = state_change.get('newValue', '')

        if new_state in ['Done', '5 - Done', 'Closed']:
            work_item_id = update['workItemId']
            revised_date = update.get('revisedDate', '')

            # Get iteration at time of completion
            iteration = None
            if 'System.IterationPath' in fields:
                iteration = fields['System.IterationPath'].get('newValue', '')
            else:
                # Check the work item itself
                for wi in work_items:
                    if wi['id'] == work_item_id:
                        iteration = wi.get('fields', {}).get('System.IterationPath', 'Unknown')
                        break

            completion_events.append({
                'workItemId': work_item_id,
                'completedDate': revised_date,
                'iteration': iteration
            })

print(f"   ✓ Found {len(completion_events)} completion events")
print("")

# Analyze sprint vs completion timing
# Sprint boundaries (approximate from ETF analysis):
sprints = {
    'Sprint 20': ('2025-09-22', '2025-10-03'),
    'Sprint 21': ('2025-10-06', '2025-10-17'),
    'Sprint 22': ('2025-10-20', '2025-10-31'),
    'Sprint 23': ('2025-11-03', '2025-11-14'),
    'Sprint 24': ('2025-11-17', '2025-11-28')
}

def get_sprint_for_date(date_str):
    try:
        date = datetime.fromisoformat(date_str.replace('Z', '+00:00')).date()
        for sprint_name, (start, end) in sprints.items():
            start_date = datetime.strptime(start, '%Y-%m-%d').date()
            end_date = datetime.strptime(end, '%Y-%m-%d').date()
            if start_date <= date <= end_date:
                return sprint_name
    except:
        pass
    return 'Unknown'

# Categorize completions
sprint_analysis = defaultdict(lambda: {
    'completed_in_sprint': 0,
    'completed_later': 0
})

for event in completion_events:
    completed_sprint = get_sprint_for_date(event['completedDate'])
    assigned_sprint = event['iteration'].split('\\')[-1] if event['iteration'] else 'Unknown'

    if 'Sprint' in assigned_sprint and 'Sprint' in completed_sprint:
        if assigned_sprint == completed_sprint:
            sprint_analysis[assigned_sprint]['completed_in_sprint'] += 1
        else:
            sprint_analysis[assigned_sprint]['completed_later'] += 1

print("   📊 Sprint Completion Analysis:")
print("")
for sprint in sorted(sprint_analysis.keys()):
    data = sprint_analysis[sprint]
    in_sprint = data['completed_in_sprint']
    later = data['completed_later']
    total = in_sprint + later
    if total > 0:
        in_sprint_pct = (in_sprint / total) * 100
        print(f"      {sprint}:")
        print(f"         • Completed in sprint: {in_sprint} ({in_sprint_pct:.1f}%)")
        print(f"         • Completed later: {later} ({100-in_sprint_pct:.1f}%)")

# Save analysis
output = {
    'total_completions': len(completion_events),
    'sprint_analysis': dict(sprint_analysis),
    'completion_events': completion_events
}

with open(f"{history_dir}/sprint_completion_analysis.json", 'w') as f:
    json.dump(output, f, indent=2)

print("")
print("   💾 Saved to: sprint_completion_analysis.json")

PYSCRIPT

echo ""
echo "============================================================"
echo "✅ WORK ITEM HISTORY ANALYSIS COMPLETE!"
echo "============================================================"
echo ""
echo "📁 Output Directory: $HISTORY_DIR"
echo ""
echo "📄 Key Files Generated:"
echo "   • all_work_item_updates.json - All update records (every change)"
echo "   • assignment_changes_analysis.json - Reassignment analysis"
echo "   • sprint_completion_analysis.json - Sprint completion patterns"
echo "   • etf_work_item_ids.txt - ETF-related work items"
echo "   • revisions/etf_wi_*_revisions.json - ETF work item revision history"
echo ""
echo "🔍 Ready for deep forensic analysis!"
echo "============================================================"
