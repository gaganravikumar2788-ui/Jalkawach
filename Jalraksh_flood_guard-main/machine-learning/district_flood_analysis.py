
import pandas as pd

# Load complete historical flood inventory
df = pd.read_csv("data/India_Flood_Inventory_v3.csv")

# Keep records with district information
df = df.dropna(subset=["Districts"])

# Split records containing multiple districts
districts = (
    df["Districts"]
    .astype(str)
    .str.split(r"[,;]")
    .explode()
    .str.strip()
)

# Remove empty values
districts = districts[districts != ""]

# Count flood events by district
district_counts = districts.value_counts()

print("\nTOP 30 DISTRICTS BY RECORDED FLOOD EVENTS")
print("=========================================")

print(district_counts.head(30).to_string())

# Save results
district_counts.to_csv("data/flood_events_by_district.csv")

print("\nTotal districts found:", len(district_counts))
print("District analysis saved successfully!")
