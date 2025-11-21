#!/usr/bin/env python3
"""
Convert AAS team members JSON to TOON format.
Extracts team_members array and excludes the specialization attribute.
"""

import json
import toon_format

# Paths
SOURCE_FILE = "/Users/axos-agallentes/git/abcteam-metrics/data/aas_team_members.json"
OUTPUT_FILE = "docs/context/aas_team_members.toon"

def main():
    # Read the source JSON file
    print(f"Reading source file: {SOURCE_FILE}")
    with open(SOURCE_FILE, 'r') as f:
        data = json.load(f)

    # Extract team_members array
    team_members = data.get('team_members', [])
    print(f"Found {len(team_members)} team members")

    # Filter out the specialization attribute from each member
    filtered_members = []
    for member in team_members:
        filtered_member = {
            key: value
            for key, value in member.items()
            if key != 'specialization'
        }
        filtered_members.append(filtered_member)

    print(f"Filtered out 'specialization' attribute from all members")

    # Convert to TOON format
    print("Converting to TOON format...")
    toon_output = toon_format.encode(filtered_members)

    # Write to output file
    print(f"Writing output to: {OUTPUT_FILE}")
    with open(OUTPUT_FILE, 'w') as f:
        f.write(toon_output)

    print(f"✓ Successfully converted to TOON format!")
    print(f"✓ Output saved to: {OUTPUT_FILE}")
    print(f"\nPreview of output (first 500 chars):")
    print(toon_output[:500])

if __name__ == "__main__":
    main()
