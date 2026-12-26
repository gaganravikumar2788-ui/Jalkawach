"""Train and evaluate a 24-hour flood risk Random Forest classifier (academic prototype).

Uses strictly prediction-time input features from data/training_dataset.csv,
a chronological 80/20 split with a 14-day temporal gap to prevent leakage,
and saves the model pipeline, evaluation report, and diagnostic plots.
"""
from __future__ import annotations

from pathlib import Path

import joblib
import matplotlib
import pandas as pd
from sklearn.ensemble import RandomForestClassifier
from sklearn.impute import SimpleImputer
from sklearn.metrics import (
    ConfusionMatrixDisplay,
    accuracy_score,
    classification_report,
    confusion_matrix,
    f1_score,
    precision_score,
    recall_score,
    roc_auc_score,
)
from sklearn.pipeline import Pipeline

matplotlib.use("Agg")
import matplotlib.pyplot as plt  # noqa: E402

BASE_DIR = Path(__file__).resolve().parent
TRAINING_CSV = BASE_DIR / "data" / "training_dataset.csv"
MODELS_DIR = BASE_DIR / "models"
MODEL_PATH = MODELS_DIR / "flood_random_forest.joblib"
REPORT_PATH = BASE_DIR / "model_evaluation_report.txt"
CM_PLOT_PATH = MODELS_DIR / "confusion_matrix.png"
FI_PLOT_PATH = MODELS_DIR / "feature_importance.png"

FEATURE_COLS = [
    "precipitation_sum",
    "temperature_2m_mean",
    "relative_humidity_2m_mean",
    "soil_moisture_0_to_7cm_mean",
    "river_discharge",
    "latitude",
    "longitude",
    "precip_7d_sum",
]
TARGET_COL = "target_flood_next_24h"
GAP_DAYS = 14


def main() -> None:
    df = pd.read_csv(TRAINING_CSV)
    df["time"] = pd.to_datetime(df["time"], errors="coerce")

    print("=== Dataset Inspection ===")
    print("Shape:", df.shape)
    print("Columns:", df.columns.tolist())
    print("Duplicate (time, district, state) rows:", int(df.duplicated(subset=["time", "district", "state"]).sum()))
    print("Missing values in selected features + target:")
    print(df[FEATURE_COLS + [TARGET_COL]].isnull().sum())

    # Drop any invalid timestamps/targets without modifying the source CSV
    df = df.dropna(subset=["time", TARGET_COL]).copy()
    df = df.drop_duplicates(subset=["time", "district", "state"]).copy()
    df[TARGET_COL] = df[TARGET_COL].astype(int)
    df = df.sort_values("time").reset_index(drop=True)

    # Verify both positive (1) and proxy-negative (0) samples exist
    class_counts = df[TARGET_COL].value_counts().to_dict()
    print("Overall class distribution:", class_counts)
    if 1 not in class_counts or 0 not in class_counts:
        raise ValueError("Dataset must contain both positive (1) and proxy-negative (0) classes.")

    # Chronological 80/20 split by date with a 14-day temporal gap to prevent
    # rolling-window (precip_7d_sum) and next-day target overlap across boundaries.
    split_idx = int(len(df) * 0.80)
    train_cutoff_date = df.iloc[split_idx]["time"].normalize()
    test_start_date = train_cutoff_date + pd.Timedelta(days=GAP_DAYS)

    train_df = df[df["time"] <= train_cutoff_date].copy()
    test_df = df[df["time"] >= test_start_date].copy()
    gap_dropped = len(df) - len(train_df) - len(test_df)

    if train_df[TARGET_COL].nunique() < 2 or test_df[TARGET_COL].nunique() < 2:
        raise ValueError(
            "Chronological split resulted in a single class in train or test set; "
            "dataset is unsuitable for binary evaluation."
        )

    X_train = train_df[FEATURE_COLS]
    y_train = train_df[TARGET_COL]
    X_test = test_df[FEATURE_COLS]
    y_test = test_df[TARGET_COL]

    # Pipeline: median imputer fit ONLY on training data + balanced RandomForestClassifier
    pipeline = Pipeline(
        steps=[
            ("imputer", SimpleImputer(strategy="median")),
            (
                "classifier",
                RandomForestClassifier(
                    n_estimators=200,
                    max_depth=14,
                    min_samples_leaf=5,
                    class_weight="balanced",
                    random_state=42,
                    n_jobs=-1,
                ),
            ),
        ]
    )
    pipeline.fit(X_train, y_train)

    y_pred = pipeline.predict(X_test)
    y_prob = pipeline.predict_proba(X_test)[:, 1]

    acc = accuracy_score(y_test, y_pred)
    prec = precision_score(y_test, y_pred, zero_division=0)
    rec = recall_score(y_test, y_pred, zero_division=0)
    f1 = f1_score(y_test, y_pred, zero_division=0)
    roc_auc = roc_auc_score(y_test, y_prob) if y_test.nunique() == 2 else None
    cm = confusion_matrix(y_test, y_pred, labels=[0, 1])

    clf = pipeline.named_steps["classifier"]
    importances = pd.Series(clf.feature_importances_, index=FEATURE_COLS).sort_values(ascending=False)

    MODELS_DIR.mkdir(parents=True, exist_ok=True)

    # Save Confusion Matrix visualization
    fig_cm, ax_cm = plt.subplots(figsize=(6, 5))
    disp = ConfusionMatrixDisplay(confusion_matrix=cm, display_labels=["Proxy Non-Flood (0)", "Flood (1)"])
    disp.plot(ax=ax_cm, cmap="Blues", values_format="d")
    ax_cm.set_title("FloodGuard AI - 24h Forecast Confusion Matrix\n(Academic Prototype / Proxy Negatives)")
    fig_cm.tight_layout()
    fig_cm.savefig(CM_PLOT_PATH, dpi=150)
    plt.close(fig_cm)

    # Save Feature Importance visualization
    fig_fi, ax_fi = plt.subplots(figsize=(8, 5))
    importances.sort_values(ascending=True).plot(kind="barh", ax=ax_fi, color="#1D4ED8")
    ax_fi.set_title("Random Forest Feature Importances (24h Flood Forecast)")
    ax_fi.set_xlabel("Importance")
    fig_fi.tight_layout()
    fig_fi.savefig(FI_PLOT_PATH, dpi=150)
    plt.close(fig_fi)

    # Save trained model + preprocessing + metadata via joblib
    artifact = {
        "pipeline": pipeline,
        "feature_columns": FEATURE_COLS,
        "target_column": TARGET_COL,
        "train_cutoff_date": str(train_cutoff_date.date()),
        "test_start_date": str(test_start_date.date()),
        "gap_days": GAP_DAYS,
        "metrics": {
            "accuracy": float(acc),
            "precision": float(prec),
            "recall": float(rec),
            "f1_score": float(f1),
            "roc_auc": float(roc_auc) if roc_auc is not None else None,
            "confusion_matrix": cm.tolist(),
        },
        "disclaimer": (
            "Academic prototype trained and evaluated using proxy non-flood labels. "
            "Does not establish real-world operational flood prediction accuracy."
        ),
    }
    joblib.dump(artifact, MODEL_PATH)

    cls_report = classification_report(
        y_test, y_pred, target_names=["Proxy Non-Flood (0)", "Flood (1)"], zero_division=0
    )

    report_lines = [
        "========================================================================",
        "FLOODGUARD AI - RANDOM FOREST MODEL EVALUATION REPORT (PROTOTYPE)",
        "========================================================================",
        "",
        "IMPORTANT DISCLAIMER:",
        "  Evaluation uses proxy non-flood labels (not verified non-flood observations)",
        "  and does NOT establish real-world operational flood prediction accuracy.",
        "  This is an academic prototype, not a certified flood warning system.",
        "",
        "1. CHRONOLOGICAL SPLIT SUMMARY",
        f"  - Train date range: {train_df['time'].min().date()} to {train_df['time'].max().date()}",
        f"  - Temporal gap:     {GAP_DAYS} days ({gap_dropped} rows excluded across boundary)",
        f"  - Test date range:  {test_df['time'].min().date()} to {test_df['time'].max().date()}",
        f"  - Train samples:    {len(X_train)} (Flood=1: {int(y_train.sum())}, Proxy Non-Flood=0: {int((y_train == 0).sum())})",
        f"  - Test samples:     {len(X_test)} (Flood=1: {int(y_test.sum())}, Proxy Non-Flood=0: {int((y_test == 0).sum())})",
        "",
        "2. INPUT FEATURES (PREDICTION-TIME ONLY)",
        *[f"  - {c}" for c in FEATURE_COLS],
        "",
        "3. TEST SET EVALUATION METRICS",
        f"  - Accuracy : {acc:.4f}",
        f"  - Precision: {prec:.4f}",
        f"  - Recall   : {rec:.4f}",
        f"  - F1-Score : {f1:.4f}",
        f"  - ROC-AUC  : {roc_auc:.4f}" if roc_auc is not None else "  - ROC-AUC  : N/A",
        "",
        "Confusion Matrix (rows=Actual [0, 1], cols=Predicted [0, 1]):",
        f"  {cm[0].tolist()}",
        f"  {cm[1].tolist()}",
        "",
        "Classification Report:",
        cls_report,
        "4. FEATURE IMPORTANCES",
        *[f"  - {feat}: {val:.4f}" for feat, val in importances.items()],
        "",
        "5. SAVED ARTIFACTS",
        f"  - Model pipeline:  {MODEL_PATH}",
        f"  - Confusion matrix: {CM_PLOT_PATH}",
        f"  - Feature importances: {FI_PLOT_PATH}",
    ]

    REPORT_PATH.write_text("\n".join(report_lines), encoding="utf-8")
    print("\n" + "\n".join(report_lines))


if __name__ == "__main__":
    main()
