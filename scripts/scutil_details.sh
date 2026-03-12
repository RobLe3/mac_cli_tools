#!/bin/bash

# Output file for scutil details
OUTPUT_FILE="scutil_list_details.txt"

# Clear the output file if it exists
> "$OUTPUT_FILE"

# Start scutil and list all keys
echo "Listing all scutil keys..." >> "$OUTPUT_FILE"
scutil list >> "$OUTPUT_FILE"

# Extract and process all keys
echo -e "\nFetching details for each key...\n" >> "$OUTPUT_FILE"
for KEY in $(scutil list | awk '{print $1}'); do
    echo "Details for key: $KEY" >> "$OUTPUT_FILE"
    scutil show "$KEY" >> "$OUTPUT_FILE" 2>&1
    echo -e "\n" >> "$OUTPUT_FILE"
done

echo "Details saved to $OUTPUT_FILE"

