#!/bin/bash
set -e

# Comprehensive July-November 2025 Data Fetcher for ABC Team
# Downloads all work items for forensic analysis of performance concerns
# Date range: July 1 - November 21, 2025

ORGANIZATION="bofaz"
PROJECT="AAS"
START_DATE="2025-07-01"
END_DATE="2025-11-21"

# Check for PAT
if [ -z "$AZDO_PAT" ]; then
  echo "❌ Error: AZDO_PAT environment variable not set"
  echo ""
  echo "Please set it with:"
  echo "  export AZDO_PAT='your-personal-access-token'"
  echo ""
  exit 1
fi

# Team members under review
declare -a MEMBERS=(
  "Jude Marco Bayot <JudeMarco.Bayot@ph.axos.com>"
  "Erwin Biglang-awa <Erwin.BiglangAwa@ph.axos.com>"
  "Christopher Reyes <Christopher.Reyes@ph.axos.com>"
  "James Aaron Constantino <James.Constantino@ph.axos.com>"
)

# File name mapping
declare -A FILE_NAMES=(
  ["Jude Marco Bayot <JudeMarco.Bayot@ph.axos.com>"]="jude_marco_bayot"
  ["Erwin Biglang-awa <Erwin.BiglangAwa@ph.axos.com>"]="erwin_biglangawa"
  ["Christopher Reyes <Christopher.Reyes@ph.axos.com>"]="christopher_reyes"
  ["James Aaron Constantino <James.Constantino@ph.axos.com>"]="james_constantino"
)

# Create output directory
OUTPUT_DIR="data/july_november_2025"
mkdir -p "$OUTPUT_DIR"
mkdir -p "$OUTPUT_DIR/individual"
mkdir -p "$OUTPUT_DIR/history"

echo "============================================================"
echo "🔍 ABC Team Forensic Data Collection"
echo "============================================================"
echo "Period: $START_DATE to $END_DATE"
echo "Organization: $ORGANIZATION"
echo "Project: $PROJECT"
echo "Output: $OUTPUT_DIR"
echo "============================================================"
echo ""

# Track overall statistics
TOTAL_ITEMS=0
declare -A MEMBER_COUNTS

# Phase 1: Fetch work items for each team member
echo "📥 PHASE 1: Fetching Work Items by Team Member"
echo "-----------------------------------------------------------"
echo ""

for MEMBER in "${MEMBERS[@]}"; do
  FILE_NAME="${FILE_NAMES[$MEMBER]}"
  echo "👤 Processing: $MEMBER"
  echo "   File prefix: $FILE_NAME"

  # Step 1: Create WIQL query
  WIQL_FILE="$OUTPUT_DIR/individual/${FILE_NAME}_wiql.sql"
  cat > "$WIQL_FILE" <<EOF
SELECT [System.Id]
FROM WorkItems
WHERE [System.AssignedTo] = '$MEMBER'
AND [System.ChangedDate] >= '$START_DATE'
AND [System.ChangedDate] <= '$END_DATE'
ORDER BY [System.ChangedDate] DESC
EOF

  # Step 2: Execute WIQL
  echo "   🔍 Executing WIQL query..."
  WIQL_BODY_FILE="$OUTPUT_DIR/individual/${FILE_NAME}_wiql_body.json"
  jq -Rs '{query: .}' "$WIQL_FILE" > "$WIQL_BODY_FILE"

  WIQL_RESPONSE_FILE="$OUTPUT_DIR/individual/${FILE_NAME}_wiql_response.json"
  curl -sS -u ":$AZDO_PAT" \
    -H 'Content-Type: application/json' \
    -d @"$WIQL_BODY_FILE" \
    "https://dev.azure.com/$ORGANIZATION/$PROJECT/_apis/wit/wiql?api-version=7.1" \
    > "$WIQL_RESPONSE_FILE"

  # Step 3: Extract IDs
  IDS_FILE="$OUTPUT_DIR/individual/${FILE_NAME}_ids.txt"
  jq -r '.workItems[].id' "$WIQL_RESPONSE_FILE" | paste -sd, - > "$IDS_FILE"

  ITEM_COUNT=$(jq '.workItems | length' "$WIQL_RESPONSE_FILE")
  echo "   📊 Found $ITEM_COUNT work items"

  MEMBER_COUNTS["$MEMBER"]=$ITEM_COUNT
  TOTAL_ITEMS=$((TOTAL_ITEMS + ITEM_COUNT))

  if [ "$ITEM_COUNT" -eq 0 ]; then
    echo "   ⚠️  No work items found, skipping..."
    echo "[]" > "$OUTPUT_DIR/individual/${FILE_NAME}_work_items_full.json"
    echo ""
    continue
  fi

  # Step 4: Fetch full work items in batches of 200
  echo "   📦 Fetching full work items with all fields..."
  python3 - <<PY
import json, subprocess, os, sys

file_name = "$FILE_NAME"
ids_file = f"$OUTPUT_DIR/individual/{file_name}_ids.txt"
output_file = f"$OUTPUT_DIR/individual/{file_name}_work_items_full.json"

# Read IDs
with open(ids_file, 'r') as f:
    ids_str = f.read().strip()
    if not ids_str:
        with open(output_file, 'w') as out:
            json.dump([], out, indent=2)
        sys.exit(0)
    ids = [int(x) for x in ids_str.split(',') if x]

print(f"      Processing {len(ids)} work items in batches of 200...")

def chunks(lst, n):
    for i in range(0, len(lst), n):
        yield lst[i:i+n]

all_items = []
batch_count = 0
for batch in chunks(ids, 200):
    batch_count += 1
    body = json.dumps({"ids": batch, "\$expand": "All"})

    # Call Azure DevOps API with full expansion
    result = subprocess.run([
        'curl', '-sS', '-u', f':{os.environ["AZDO_PAT"]}',
        f'https://dev.azure.com/$ORGANIZATION/$PROJECT/_apis/wit/workitemsbatch?api-version=7.1',
        '-H', 'Content-Type: application/json',
        '-d', body
    ], capture_output=True, text=True)

    if result.returncode != 0:
        print(f"      ❌ Error fetching batch {batch_count}: {result.stderr}", file=sys.stderr)
        continue

    data = json.loads(result.stdout)
    batch_items = data.get('value', [])
    all_items.extend(batch_items)
    print(f"      Batch {batch_count}: ✓ {len(batch_items)} items (Total: {len(all_items)})")

# Save to file
with open(output_file, 'w') as f:
    json.dump(all_items, f, indent=2)

print(f"      💾 Saved {len(all_items)} work items")
PY

  echo "   ✅ Completed $MEMBER"
  echo ""
done

# Phase 2: Merge all work items into single file
echo ""
echo "🔄 PHASE 2: Merging All Work Items"
echo "-----------------------------------------------------------"
python3 - <<PY
import json, glob

print("   Combining individual files...")
all_work_items = []
member_summary = {}

for file_path in glob.glob("$OUTPUT_DIR/individual/*_work_items_full.json"):
    with open(file_path, 'r') as f:
        items = json.load(f)
        all_work_items.extend(items)

        # Extract member name from filename
        member = file_path.split('/')[-1].replace('_work_items_full.json', '').replace('_', ' ').title()
        member_summary[member] = len(items)

# Save combined file
output_file = "$OUTPUT_DIR/all_work_items_july_november_2025.json"
with open(output_file, 'w') as f:
    json.dump(all_work_items, f, indent=2)

print(f"   ✅ Combined {len(all_work_items)} total work items")
print(f"   💾 Saved to: {output_file}")
print("")
print("   Summary by member:")
for member, count in sorted(member_summary.items()):
    print(f"      • {member}: {count} items")
PY

echo ""

# Phase 3: Query for related bugs and incidents
echo ""
echo "🐛 PHASE 3: Fetching Related Bugs & Incidents"
echo "-----------------------------------------------------------"

# Query for bugs in the same timeframe
BUGS_WIQL_FILE="$OUTPUT_DIR/bugs_incidents_wiql.sql"
cat > "$BUGS_WIQL_FILE" <<EOF
SELECT [System.Id], [System.Title], [System.State], [System.CreatedDate], [Microsoft.VSTS.Common.Severity]
FROM WorkItems
WHERE [System.WorkItemType] = 'Bug'
AND [System.CreatedDate] >= '$START_DATE'
AND [System.CreatedDate] <= '$END_DATE'
AND [System.AreaPath] UNDER 'AAS'
ORDER BY [Microsoft.VSTS.Common.Severity] ASC, [System.CreatedDate] DESC
EOF

echo "   🔍 Querying for bugs in timeframe..."
BUGS_WIQL_BODY="$OUTPUT_DIR/bugs_wiql_body.json"
jq -Rs '{query: .}' "$BUGS_WIQL_FILE" > "$BUGS_WIQL_BODY"

BUGS_RESPONSE="$OUTPUT_DIR/bugs_wiql_response.json"
curl -sS -u ":$AZDO_PAT" \
  -H 'Content-Type: application/json' \
  -d @"$BUGS_WIQL_BODY" \
  "https://dev.azure.com/$ORGANIZATION/$PROJECT/_apis/wit/wiql?api-version=7.1" \
  > "$BUGS_RESPONSE"

BUG_COUNT=$(jq '.workItems | length' "$BUGS_RESPONSE")
echo "   📊 Found $BUG_COUNT bugs/incidents"

if [ "$BUG_COUNT" -gt 0 ]; then
  # Fetch full bug details
  BUGS_IDS=$(jq -r '.workItems[].id' "$BUGS_RESPONSE" | paste -sd, -)

  python3 - <<PY
import json, subprocess, os

ids_str = "$BUGS_IDS"
if not ids_str:
    print("   No bug IDs to fetch")
else:
    ids = [int(x) for x in ids_str.split(',') if x]

    def chunks(lst, n):
        for i in range(0, len(lst), n):
            yield lst[i:i+n]

    all_bugs = []
    for batch in chunks(ids, 200):
        body = json.dumps({"ids": batch, "\$expand": "All"})

        result = subprocess.run([
            'curl', '-sS', '-u', f':{os.environ["AZDO_PAT"]}',
            f'https://dev.azure.com/$ORGANIZATION/$PROJECT/_apis/wit/workitemsbatch?api-version=7.1',
            '-H', 'Content-Type: application/json',
            '-d', body
        ], capture_output=True, text=True)

        if result.returncode == 0:
            data = json.loads(result.stdout)
            all_bugs.extend(data.get('value', []))

    with open("$OUTPUT_DIR/bugs_incidents_full.json", 'w') as f:
        json.dump(all_bugs, f, indent=2)

    print(f"   ✅ Saved {len(all_bugs)} bug details")
PY
else
  echo "   ℹ️  No bugs found in timeframe"
  echo "[]" > "$OUTPUT_DIR/bugs_incidents_full.json"
fi

echo ""

# Phase 4: Generate summary statistics
echo ""
echo "📊 PHASE 4: Generating Summary Statistics"
echo "-----------------------------------------------------------"

python3 - <<PY
import json
from datetime import datetime
from collections import defaultdict

print("   Analyzing collected data...")

# Load all work items
with open("$OUTPUT_DIR/all_work_items_july_november_2025.json", 'r') as f:
    all_items = json.load(f)

# Load bugs
with open("$OUTPUT_DIR/bugs_incidents_full.json", 'r') as f:
    bugs = json.load(f)

# Analyze by month
monthly_counts = defaultdict(lambda: {"total": 0, "completed": 0, "bugs": 0})

for item in all_items:
    changed_date = item.get('fields', {}).get('System.ChangedDate', '')
    if changed_date:
        month = changed_date[:7]  # YYYY-MM
        monthly_counts[month]["total"] += 1

        state = item.get('fields', {}).get('System.State', '')
        if state in ['Done', '5 - Done', 'Closed']:
            monthly_counts[month]["completed"] += 1

for bug in bugs:
    created_date = bug.get('fields', {}).get('System.CreatedDate', '')
    if created_date:
        month = created_date[:7]
        monthly_counts[month]["bugs"] += 1

# Analyze by work item type
type_counts = defaultdict(int)
for item in all_items:
    wit_type = item.get('fields', {}).get('System.WorkItemType', 'Unknown')
    type_counts[wit_type] += 1

# Analyze by state
state_counts = defaultdict(int)
for item in all_items:
    state = item.get('fields', {}).get('System.State', 'Unknown')
    state_counts[state] += 1

# Generate summary
summary = {
    "collection_date": datetime.now().isoformat(),
    "date_range": {
        "start": "$START_DATE",
        "end": "$END_DATE"
    },
    "totals": {
        "work_items": len(all_items),
        "bugs_incidents": len(bugs)
    },
    "by_month": dict(monthly_counts),
    "by_type": dict(type_counts),
    "by_state": dict(state_counts),
    "by_member": {}
}

# Add per-member stats
for member_key, member_display in [
    ("jude_marco_bayot", "Jude Marco Bayot"),
    ("erwin_biglangawa", "Erwin Biglang-awa"),
    ("christopher_reyes", "Christopher Reyes"),
    ("james_constantino", "James Aaron Constantino")
]:
    try:
        with open(f"$OUTPUT_DIR/individual/{member_key}_work_items_full.json", 'r') as f:
            member_items = json.load(f)
            summary["by_member"][member_display] = {
                "total_items": len(member_items),
                "completed": sum(1 for item in member_items
                               if item.get('fields', {}).get('System.State') in ['Done', '5 - Done', 'Closed']),
                "in_progress": sum(1 for item in member_items
                                 if item.get('fields', {}).get('System.State') == 'In Progress'),
                "bugs": sum(1 for item in member_items
                          if item.get('fields', {}).get('System.WorkItemType') == 'Bug')
            }
    except FileNotFoundError:
        pass

# Save summary
with open("$OUTPUT_DIR/collection_summary.json", 'w') as f:
    json.dump(summary, f, indent=2)

print("   ✅ Summary generated")
print("")
print("   📈 Quick Stats:")
print(f"      • Total work items: {summary['totals']['work_items']}")
print(f"      • Bugs/incidents: {summary['totals']['bugs_incidents']}")
print("")
print("   📅 By Month:")
for month in sorted(monthly_counts.keys()):
    data = monthly_counts[month]
    completion_rate = (data['completed'] / data['total'] * 100) if data['total'] > 0 else 0
    print(f"      • {month}: {data['total']} items, {data['completed']} completed ({completion_rate:.1f}%), {data['bugs']} bugs")
PY

echo ""
echo "============================================================"
echo "✅ DATA COLLECTION COMPLETE!"
echo "============================================================"
echo ""
echo "📁 Output Directory: $OUTPUT_DIR"
echo ""
echo "📄 Key Files:"
echo "   • all_work_items_july_november_2025.json - All work items combined"
echo "   • bugs_incidents_full.json - All bugs/incidents"
echo "   • collection_summary.json - Statistics summary"
echo "   • individual/ - Per-developer work items"
echo ""
echo "📊 Total Items Collected: $TOTAL_ITEMS"
echo ""
echo "🔍 Ready for forensic analysis!"
echo "============================================================"
