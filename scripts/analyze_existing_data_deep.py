#!/usr/bin/env python3
"""
Deep Analysis of Existing Work Item Data
Validates assumptions and extracts metrics not covered in initial analysis
"""

import json
import sys
from datetime import datetime, timedelta
from collections import defaultdict, Counter
from typing import Dict, List, Any
import statistics

# Configuration
DATA_DIR = "data/july_november_2025"
OUTPUT_DIR = "data/july_november_2025/deep_analysis"

# ABC Team members
ABC_TEAM = {
    'Jude Marco Bayot',
    'Christopher Reyes',
    'James Aaron Constantino',
    'Erwin Biglang-awa'
}

def load_data():
    """Load all work items"""
    print("📂 Loading work item data...")
    with open(f"{DATA_DIR}/all_work_items_july_november_2025.json", 'r') as f:
        items = json.load(f)
    print(f"   ✓ Loaded {len(items)} work items")
    return items

def extract_field(item: Dict, field_name: str, default=None):
    """Safely extract field from work item"""
    return item.get('fields', {}).get(field_name, default)

def parse_date(date_str: str):
    """Parse ISO date string"""
    if not date_str:
        return None
    try:
        return datetime.fromisoformat(date_str.replace('Z', '+00:00'))
    except:
        return None

def get_month(date_str: str):
    """Extract YYYY-MM from date string"""
    if not date_str:
        return None
    return date_str[:7]

def analyze_cycle_times(items: List[Dict]):
    """Analyze cycle times - creation to completion"""
    print("\n📏 METRIC 1: Cycle Time Analysis")
    print("="*70)

    cycle_times_by_member = defaultdict(list)
    cycle_times_by_month = defaultdict(list)
    cycle_times_by_type = defaultdict(list)

    for item in items:
        created_date = extract_field(item, 'System.CreatedDate')
        closed_date = extract_field(item, 'System.ClosedDate') or extract_field(item, 'Microsoft.VSTS.Common.ClosedDate')
        state = extract_field(item, 'System.State')
        assigned_to = extract_field(item, 'System.AssignedTo', {})
        work_item_type = extract_field(item, 'System.WorkItemType')

        if isinstance(assigned_to, dict):
            assigned_to = assigned_to.get('displayName', 'Unknown')

        # Only analyze completed items
        if state not in ['Done', '5 - Done', 'Closed'] or not created_date or not closed_date:
            continue

        created = parse_date(created_date)
        closed = parse_date(closed_date)

        if not created or not closed:
            continue

        cycle_time = (closed - created).days

        # Categorize
        cycle_times_by_member[assigned_to].append(cycle_time)
        cycle_times_by_month[get_month(created_date)].append(cycle_time)
        cycle_times_by_type[work_item_type].append(cycle_time)

    print("\n   By Team Member:")
    for member in sorted(ABC_TEAM):
        times = cycle_times_by_member.get(member, [])
        if times:
            avg = statistics.mean(times)
            median = statistics.median(times)
            print(f"      {member:30s} | Avg: {avg:5.1f} days | Median: {median:5.1f} days | Count: {len(times)}")

    print("\n   By Month:")
    for month in sorted(cycle_times_by_month.keys()):
        times = cycle_times_by_month[month]
        avg = statistics.mean(times)
        median = statistics.median(times)
        print(f"      {month} | Avg: {avg:5.1f} days | Median: {median:5.1f} days | Count: {len(times)}")

    print("\n   By Work Item Type:")
    for wit_type in sorted(cycle_times_by_type.keys()):
        times = cycle_times_by_type[wit_type]
        if len(times) >= 3:  # Only show if enough samples
            avg = statistics.mean(times)
            median = statistics.median(times)
            print(f"      {wit_type:20s} | Avg: {avg:5.1f} days | Median: {median:5.1f} days | Count: {len(times)}")

    return {
        'by_member': {k: {'avg': statistics.mean(v), 'median': statistics.median(v), 'count': len(v)}
                      for k, v in cycle_times_by_member.items() if v},
        'by_month': {k: {'avg': statistics.mean(v), 'median': statistics.median(v), 'count': len(v)}
                     for k, v in cycle_times_by_month.items() if v}
    }

def analyze_estimation_accuracy(items: List[Dict]):
    """Analyze estimation accuracy over time"""
    print("\n📊 METRIC 2: Estimation Accuracy Deep Dive")
    print("="*70)

    estimation_by_member = defaultdict(lambda: {'estimates': [], 'actuals': [], 'items': []})
    estimation_by_month = defaultdict(lambda: {'estimates': [], 'actuals': [], 'items': []})

    for item in items:
        original_estimate = extract_field(item, 'Microsoft.VSTS.Scheduling.OriginalEstimate')
        completed_work = extract_field(item, 'Microsoft.VSTS.Scheduling.CompletedWork')
        assigned_to = extract_field(item, 'System.AssignedTo', {})
        created_date = extract_field(item, 'System.CreatedDate')

        if isinstance(assigned_to, dict):
            assigned_to = assigned_to.get('displayName', 'Unknown')

        if original_estimate and completed_work and original_estimate > 0:
            variance_pct = ((completed_work - original_estimate) / original_estimate) * 100

            estimation_by_member[assigned_to]['estimates'].append(original_estimate)
            estimation_by_member[assigned_to]['actuals'].append(completed_work)
            estimation_by_member[assigned_to]['items'].append({
                'id': item['id'],
                'estimate': original_estimate,
                'actual': completed_work,
                'variance_pct': variance_pct
            })

            month = get_month(created_date)
            if month:
                estimation_by_month[month]['estimates'].append(original_estimate)
                estimation_by_month[month]['actuals'].append(completed_work)

    print("\n   By Team Member:")
    for member in sorted(ABC_TEAM):
        data = estimation_by_member.get(member)
        if data and data['estimates']:
            total_estimate = sum(data['estimates'])
            total_actual = sum(data['actuals'])
            variance_pct = ((total_actual - total_estimate) / total_estimate) * 100 if total_estimate > 0 else 0

            # Individual item accuracy
            item_variances = [item['variance_pct'] for item in data['items']]
            avg_variance = statistics.mean(item_variances) if item_variances else 0
            median_variance = statistics.median(item_variances) if item_variances else 0

            # Items with high variance
            high_variance = [item for item in data['items'] if abs(item['variance_pct']) > 50]

            print(f"\n      {member}:")
            print(f"         Total Estimate: {total_estimate:.1f}h | Total Actual: {total_actual:.1f}h")
            print(f"         Variance: {variance_pct:+.1f}%")
            print(f"         Avg Item Variance: {avg_variance:+.1f}% | Median: {median_variance:+.1f}%")
            print(f"         Items with estimates: {len(data['items'])}")
            print(f"         High variance items (>50%): {len(high_variance)}")

            if high_variance:
                print(f"         Top 3 estimation misses:")
                for item in sorted(high_variance, key=lambda x: abs(x['variance_pct']), reverse=True)[:3]:
                    print(f"            WI #{item['id']}: Est {item['estimate']}h → Act {item['actual']}h ({item['variance_pct']:+.0f}%)")

    print("\n   Trend Over Time:")
    for month in sorted(estimation_by_month.keys()):
        data = estimation_by_month[month]
        if data['estimates']:
            total_estimate = sum(data['estimates'])
            total_actual = sum(data['actuals'])
            variance_pct = ((total_actual - total_estimate) / total_estimate) * 100 if total_estimate > 0 else 0
            print(f"      {month} | Variance: {variance_pct:+6.1f}% | Items: {len(data['estimates'])}")

    return {
        'by_member': {k: {
            'total_estimate': sum(v['estimates']),
            'total_actual': sum(v['actuals']),
            'variance_pct': ((sum(v['actuals']) - sum(v['estimates'])) / sum(v['estimates']) * 100) if sum(v['estimates']) > 0 else 0,
            'item_count': len(v['estimates'])
        } for k, v in estimation_by_member.items() if v['estimates']},
        'by_month': {k: {
            'variance_pct': ((sum(v['actuals']) - sum(v['estimates'])) / sum(v['estimates']) * 100) if sum(v['estimates']) > 0 else 0
        } for k, v in estimation_by_month.items() if v['estimates']}
    }

def analyze_work_item_age(items: List[Dict]):
    """Analyze age of incomplete work items"""
    print("\n⏰ METRIC 3: Work Item Age Analysis (Incomplete Items)")
    print("="*70)

    incomplete_by_member = defaultdict(list)
    from datetime import timezone
    now = datetime.now(timezone.utc)

    for item in items:
        state = extract_field(item, 'System.State')
        if state in ['Done', '5 - Done', 'Closed', 'Removed']:
            continue

        created_date = extract_field(item, 'System.CreatedDate')
        assigned_to = extract_field(item, 'System.AssignedTo', {})

        if isinstance(assigned_to, dict):
            assigned_to = assigned_to.get('displayName', 'Unknown')

        created = parse_date(created_date)
        if created:
            age_days = (now - created).days
            incomplete_by_member[assigned_to].append({
                'id': item['id'],
                'age_days': age_days,
                'state': state,
                'type': extract_field(item, 'System.WorkItemType')
            })

    print("\n   Incomplete Work Items by Member:")
    for member in sorted(ABC_TEAM):
        items_list = incomplete_by_member.get(member, [])
        if items_list:
            ages = [i['age_days'] for i in items_list]
            avg_age = statistics.mean(ages)
            max_age = max(ages)
            old_items = [i for i in items_list if i['age_days'] > 60]

            print(f"\n      {member}:")
            print(f"         Incomplete items: {len(items_list)}")
            print(f"         Average age: {avg_age:.1f} days")
            print(f"         Oldest item: {max_age} days (WI #{[i for i in items_list if i['age_days'] == max_age][0]['id']})")
            print(f"         Items >60 days old: {len(old_items)}")

            if old_items:
                print(f"         Oldest 3 items:")
                for item in sorted(old_items, key=lambda x: x['age_days'], reverse=True)[:3]:
                    print(f"            WI #{item['id']}: {item['age_days']} days | {item['state']} | {item['type']}")

    return {
        'by_member': {k: {
            'count': len(v),
            'avg_age_days': statistics.mean([i['age_days'] for i in v]),
            'max_age_days': max([i['age_days'] for i in v])
        } for k, v in incomplete_by_member.items() if v}
    }

def analyze_work_patterns(items: List[Dict]):
    """Analyze work patterns and distribution"""
    print("\n📈 METRIC 4: Work Pattern Analysis")
    print("="*70)

    # Analyze work creation vs completion timing
    created_by_month = defaultdict(int)
    completed_by_month = defaultdict(int)

    for item in items:
        created_date = extract_field(item, 'System.CreatedDate')
        closed_date = extract_field(item, 'System.ClosedDate') or extract_field(item, 'Microsoft.VSTS.Common.ClosedDate')
        state = extract_field(item, 'System.State')

        created_month = get_month(created_date)
        if created_month:
            created_by_month[created_month] += 1

        if state in ['Done', '5 - Done', 'Closed'] and closed_date:
            closed_month = get_month(closed_date)
            if closed_month:
                completed_by_month[closed_month] += 1

    print("\n   Work Creation vs Completion:")
    print("      Month       | Created | Completed | Delta")
    print("      " + "-"*50)
    for month in sorted(created_by_month.keys()):
        created = created_by_month[month]
        completed = completed_by_month.get(month, 0)
        delta = completed - created
        delta_str = f"{delta:+d}" if delta != 0 else "0"
        print(f"      {month}   | {created:7d} | {completed:9d} | {delta_str:>5s}")

    # Analyze work item complexity (by size/type)
    print("\n   Work Item Size Distribution:")
    size_buckets = {
        'Tiny (0-2h)': 0,
        'Small (2-8h)': 0,
        'Medium (8-20h)': 0,
        'Large (20-40h)': 0,
        'XLarge (>40h)': 0,
        'No estimate': 0
    }

    for item in items:
        completed_work = extract_field(item, 'Microsoft.VSTS.Scheduling.CompletedWork')

        if not completed_work:
            size_buckets['No estimate'] += 1
        elif completed_work <= 2:
            size_buckets['Tiny (0-2h)'] += 1
        elif completed_work <= 8:
            size_buckets['Small (2-8h)'] += 1
        elif completed_work <= 20:
            size_buckets['Medium (8-20h)'] += 1
        elif completed_work <= 40:
            size_buckets['Large (20-40h)'] += 1
        else:
            size_buckets['XLarge (>40h)'] += 1

    for size, count in size_buckets.items():
        pct = (count / len(items)) * 100
        print(f"      {size:20s} | {count:3d} ({pct:5.1f}%)")

    return {
        'creation_vs_completion': {
            month: {
                'created': created_by_month[month],
                'completed': completed_by_month.get(month, 0)
            } for month in created_by_month.keys()
        },
        'size_distribution': size_buckets
    }

def analyze_state_distribution(items: List[Dict]):
    """Analyze state distribution and transitions"""
    print("\n🔄 METRIC 5: State Distribution Analysis")
    print("="*70)

    states_by_month = defaultdict(lambda: defaultdict(int))
    states_by_member = defaultdict(lambda: defaultdict(int))

    for item in items:
        state = extract_field(item, 'System.State', 'Unknown')
        changed_date = extract_field(item, 'System.ChangedDate')
        assigned_to = extract_field(item, 'System.AssignedTo', {})

        if isinstance(assigned_to, dict):
            assigned_to = assigned_to.get('displayName', 'Unknown')

        month = get_month(changed_date)
        if month:
            states_by_month[month][state] += 1

        states_by_member[assigned_to][state] += 1

    print("\n   States by Month:")
    all_states = set()
    for month_states in states_by_month.values():
        all_states.update(month_states.keys())

    important_states = ['Done', '5 - Done', 'In Progress', 'To Do', 'New', 'QA in Progress', 'Ready for Test']

    for month in sorted(states_by_month.keys()):
        print(f"\n      {month}:")
        month_data = states_by_month[month]
        total = sum(month_data.values())
        for state in important_states:
            count = month_data.get(state, 0)
            if count > 0:
                pct = (count / total) * 100
                print(f"         {state:20s} | {count:3d} ({pct:5.1f}%)")

    print("\n   States by Team Member:")
    for member in sorted(ABC_TEAM):
        member_data = states_by_member.get(member, {})
        if member_data:
            print(f"\n      {member}:")
            total = sum(member_data.values())
            for state in important_states:
                count = member_data.get(state, 0)
                if count > 0:
                    pct = (count / total) * 100
                    print(f"         {state:20s} | {count:3d} ({pct:5.1f}%)")

    return {
        'by_month': {k: dict(v) for k, v in states_by_month.items()},
        'by_member': {k: dict(v) for k, v in states_by_member.items()}
    }

def analyze_etf_program_details(items: List[Dict]):
    """Detailed analysis of ETF Program work items"""
    print("\n🔍 METRIC 6: ETF Program (PBI #2088194) Detailed Analysis")
    print("="*70)

    # Find ETF-related items
    etf_items = []
    for item in items:
        title = extract_field(item, 'System.Title', '')
        parent = extract_field(item, 'System.Parent')
        item_id = item['id']

        if '2088194' in str(title) or parent == 2088194 or item_id == 2088194:
            etf_items.append(item)

    if not etf_items:
        print("\n   ⚠️  No ETF work items found in dataset")
        return {}

    print(f"\n   Found {len(etf_items)} ETF-related work items")

    # Analyze each item
    total_estimate = 0
    total_actual = 0

    print("\n   Detailed Breakdown:")
    for item in sorted(etf_items, key=lambda x: extract_field(x, 'System.CreatedDate', '')):
        item_id = item['id']
        title = extract_field(item, 'System.Title', 'N/A')
        assigned_to = extract_field(item, 'System.AssignedTo', {})
        if isinstance(assigned_to, dict):
            assigned_to = assigned_to.get('displayName', 'Unassigned')

        state = extract_field(item, 'System.State', 'Unknown')
        created = extract_field(item, 'System.CreatedDate', '')
        closed = extract_field(item, 'System.ClosedDate', '')

        original_estimate = extract_field(item, 'Microsoft.VSTS.Scheduling.OriginalEstimate', 0)
        completed_work = extract_field(item, 'Microsoft.VSTS.Scheduling.CompletedWork', 0)

        total_estimate += original_estimate
        total_actual += completed_work

        variance = completed_work - original_estimate if original_estimate > 0 else 0
        variance_pct = (variance / original_estimate * 100) if original_estimate > 0 else 0

        print(f"\n      WI #{item_id}: {title[:60]}")
        print(f"         Assigned: {assigned_to} | State: {state}")
        print(f"         Created: {created[:10]} | Closed: {closed[:10] if closed else 'N/A'}")
        print(f"         Estimate: {original_estimate}h | Actual: {completed_work}h | Variance: {variance_pct:+.0f}%")

    print(f"\n   ETF Program Totals:")
    print(f"      Total Estimated Hours: {total_estimate}h")
    print(f"      Total Actual Hours: {total_actual}h")
    total_variance = total_actual - total_estimate
    total_variance_pct = (total_variance / total_estimate * 100) if total_estimate > 0 else 0
    print(f"      Total Variance: {total_variance:+.1f}h ({total_variance_pct:+.1f}%)")

    # Check who worked on ETF
    etf_contributors = defaultdict(float)
    for item in etf_items:
        assigned_to = extract_field(item, 'System.AssignedTo', {})
        if isinstance(assigned_to, dict):
            assigned_to = assigned_to.get('displayName', 'Unassigned')
        completed_work = extract_field(item, 'Microsoft.VSTS.Scheduling.CompletedWork', 0)
        etf_contributors[assigned_to] += completed_work

    print(f"\n   Contributors:")
    for contributor, hours in sorted(etf_contributors.items(), key=lambda x: x[1], reverse=True):
        pct = (hours / total_actual * 100) if total_actual > 0 else 0
        in_abc = "✓ ABC Team" if contributor in ABC_TEAM else "✗ Not ABC Team"
        print(f"      {contributor:30s} | {hours:6.1f}h ({pct:5.1f}%) | {in_abc}")

    return {
        'item_count': len(etf_items),
        'total_estimate': total_estimate,
        'total_actual': total_actual,
        'variance_pct': total_variance_pct,
        'contributors': dict(etf_contributors)
    }

def analyze_reopened_items(items: List[Dict]):
    """Analyze items that were reopened (quality issues)"""
    print("\n🔁 METRIC 7: Reopened Items Analysis")
    print("="*70)

    # We can't detect reopens from final state, but we can look at items in certain states
    # that suggest rework

    rework_items = []

    for item in items:
        state = extract_field(item, 'System.State', '')
        reason = extract_field(item, 'System.Reason', '')
        state_change_date = extract_field(item, 'Microsoft.VSTS.Common.StateChangeDate', '')

        # Look for indicators of rework
        rework_indicators = [
            'reactivated' in reason.lower() if reason else False,
            'reopened' in reason.lower() if reason else False,
        ]

        if any(rework_indicators):
            rework_items.append({
                'id': item['id'],
                'state': state,
                'reason': reason,
                'assigned_to': extract_field(item, 'System.AssignedTo', {}).get('displayName', 'Unknown')
                              if isinstance(extract_field(item, 'System.AssignedTo', {}), dict)
                              else extract_field(item, 'System.AssignedTo', 'Unknown')
            })

    print(f"\n   Potential Rework Items Found: {len(rework_items)}")

    if rework_items:
        print("\n   Details:")
        for item in rework_items[:10]:  # Show first 10
            print(f"      WI #{item['id']} | {item['assigned_to']} | {item['state']} | Reason: {item['reason']}")

    rework_pct = (len(rework_items) / len(items)) * 100
    print(f"\n   Rework Rate: {rework_pct:.2f}% ({len(rework_items)}/{len(items)} items)")

    return {
        'rework_count': len(rework_items),
        'rework_rate_pct': rework_pct
    }

def main():
    """Main analysis function"""
    import os
    os.makedirs(OUTPUT_DIR, exist_ok=True)

    print("="*70)
    print("  DEEP DATA ANALYSIS - VALIDATING ASSUMPTIONS WITH FACTS")
    print("="*70)
    print()

    # Load data
    items = load_data()

    # Run all analyses
    results = {}

    results['cycle_times'] = analyze_cycle_times(items)
    results['estimation_accuracy'] = analyze_estimation_accuracy(items)
    results['work_item_age'] = analyze_work_item_age(items)
    results['work_patterns'] = analyze_work_patterns(items)
    results['state_distribution'] = analyze_state_distribution(items)
    results['etf_program'] = analyze_etf_program_details(items)
    results['reopened_items'] = analyze_reopened_items(items)

    # Save results
    output_file = f"{OUTPUT_DIR}/deep_analysis_results.json"
    with open(output_file, 'w') as f:
        json.dump(results, f, indent=2)

    print("\n" + "="*70)
    print("✅ DEEP ANALYSIS COMPLETE")
    print("="*70)
    print(f"\n📁 Results saved to: {output_file}")
    print()

if __name__ == '__main__':
    main()
