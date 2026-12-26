from unittest.mock import patch

from django.test import TestCase
from rest_framework.test import APIClient

from api.ml_service import (
    EnvironmentalDataError,
    ModelLoadError,
    check_training_coverage,
)


class PredictFloodApiTests(TestCase):
    def setUp(self):
        self.client = APIClient()

    def test_missing_coordinates_returns_400(self):
        resp = self.client.post("/api/predict-flood/", {}, format="json")
        self.assertEqual(resp.status_code, 400)
        self.assertFalse(resp.json()["data_availability_status"]["available"])

    def test_out_of_range_coordinates_returns_400(self):
        resp = self.client.post(
            "/api/predict-flood/", {"latitude": 120.0, "longitude": 77.59}, format="json"
        )
        self.assertEqual(resp.status_code, 400)

    def test_training_coverage_check(self):
        # Guwahati is in the 44-district training set; Bengaluru is outside
        g_cov = check_training_coverage(26.1445, 91.7362)
        b_cov = check_training_coverage(12.9716, 77.5946)
        self.assertTrue(g_cov["within_training_coverage"])
        self.assertFalse(b_cov["within_training_coverage"])

    @patch("api.views.predict_flood_risk_24h")
    def test_missing_environmental_data_returns_422_without_fabricating(self, mock_pred):
        mock_pred.side_effect = EnvironmentalDataError(
            "River discharge unavailable", missing_fields=["river_discharge"], status_code=422
        )
        resp = self.client.post(
            "/api/predict-flood/", {"latitude": 13.08, "longitude": 80.27}, format="json"
        )
        self.assertEqual(resp.status_code, 422)
        body = resp.json()
        self.assertFalse(body["data_availability_status"]["available"])
        self.assertEqual(body["data_availability_status"]["missing_fields"], ["river_discharge"])

    @patch("api.views.predict_flood_risk_24h")
    def test_api_failure_returns_503(self, mock_pred):
        mock_pred.side_effect = EnvironmentalDataError(
            "Open-Meteo Weather Forecast API request failed", status_code=503
        )
        resp = self.client.post(
            "/api/predict-flood/", {"latitude": 12.97, "longitude": 77.59}, format="json"
        )
        self.assertEqual(resp.status_code, 503)

    @patch("api.views.predict_flood_risk_24h")
    def test_model_load_error_returns_500(self, mock_pred):
        mock_pred.side_effect = ModelLoadError("Model file missing")
        resp = self.client.post(
            "/api/predict-flood/", {"latitude": 12.97, "longitude": 77.59}, format="json"
        )
        self.assertEqual(resp.status_code, 500)

    def test_regions_catalog_includes_9_states(self):
        resp = self.client.get("/api/regions/")
        self.assertEqual(resp.status_code, 200)
        states = resp.json()["states"]
        for expected in ["Assam", "Bihar", "Kerala", "Maharashtra", "West Bengal", "Odisha", "Uttar Pradesh", "Andhra Pradesh", "Karnataka"]:
            self.assertIn(expected, states)

    def test_saved_locations_crud(self):
        # Initial GET seeds 3 defaults
        r1 = self.client.get("/api/saved-locations/")
        self.assertEqual(r1.status_code, 200)
        self.assertGreaterEqual(len(r1.json()["locations"]), 3)

        # POST adds a new location
        r2 = self.client.post(
            "/api/saved-locations/",
            {"name": "Pune", "district": "Pune", "state": "Maharashtra", "latitude": 18.5204, "longitude": 73.8567, "is_favorite": True},
            format="json",
        )
        self.assertIn(r2.status_code, (200, 201))
        loc_id = r2.json()["id"]

        # PATCH toggles favorite
        r3 = self.client.patch(f"/api/saved-locations/{loc_id}/", {"is_favorite": False}, format="json")
        self.assertEqual(r3.status_code, 200)
        self.assertFalse(r3.json()["is_favorite"])

        # DELETE removes it
        r4 = self.client.delete(f"/api/saved-locations/{loc_id}/")
        self.assertEqual(r4.status_code, 204)
