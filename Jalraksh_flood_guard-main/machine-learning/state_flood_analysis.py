
import pandas as pd

# Load historical flood records
df = pd.read_csv("data/India_Flood_Inventory_v3.csv")

# Remove empty state records
df = df.dropna(subset=["State"])

# Count flood events by state
state_counts = (
    df.groupby("State")
    .size()
    .sort_values(ascending=False)
)

print("\nFLOOD EVENTS BY STATE")
print("=====================")

print(state_counts.to_string())

print("\nTOP 15 FLOOD-PRONE STATES")
print("=========================")

print(state_counts.head(15).to_string())

# Save analysis
state_counts.to_csv("data/flood_events_by_state.csv")

print("\nAnalysis saved successfully!")

