import pandas as pd

df = pd.read_csv("data/historical_weather.csv")

print("First 5 rows:")
print(df.head())

print("\nColumn names:")
print(df.columns.tolist())

print("\nTotal records:", len(df))