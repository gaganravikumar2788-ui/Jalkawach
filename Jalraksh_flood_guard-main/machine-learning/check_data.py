
import pandas as pd

df = pd.read_csv("data/India_Flood_Inventory_v3.csv")

# Convert flood dates into proper date format
df["Start Date"] = pd.to_datetime(
    df["Start Date"],
    dayfirst=True,
    errors="coerce"
)

df["End Date"] = pd.to_datetime(
    df["End Date"],
    dayfirst=True,
    errors="coerce"
)

# Keep flood events between 2015 and 2023
floods = df[
    (df["Start Date"].dt.year >= 2015) &
    (df["Start Date"].dt.year <= 2023)
].copy()

print("Total flood events from 2015 to 2023:", len(floods))

print("\nFlood events by state:")
print(floods["State"].value_counts().to_string())

print("\nFirst 10 flood events:")
print(
    floods[["Start Date", "End Date", "State", "Districts"]]
    .head(10)
    .to_string(index=False)
)

# Save filtered records
floods.to_csv("data/floods_2015_2023.csv", index=False)

print("\nFiltered flood data saved successfully!")
