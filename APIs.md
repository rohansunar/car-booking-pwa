# API Reference

## Search Available Routes

**Method:** `POST`

**Endpoint:** `https://ebfunimhaflkhyjdaysp.supabase.co/functions/v1/search-available-routes`

**Request:**

```json
{
  "from": "Darjeeling",
  "to": "Siliguri",
  "travelDate": "2026-12-06",
  "minSeats": 1
}
```

**Response:**

```json
{
  "routes": [
    {
      "trip_id": "50000000-0000-4000-8000-000000000001",
      "operator_id": "20000000-0000-4000-8000-000000000001",
      "operator_name": "Himalayan Valley Travels",
      "vehicle_id": "40000000-0000-4000-8000-000000000001",
      "vehicle_name": "WB-73A-1001",
      "plate_no": "WB-73A-1001",
      "trip_origin": "Darjeeling",
      "trip_destination": "Siliguri",
      "trip_departs_at": "2026-12-06T00:30:00+00:00",
      "trip_arrives_at": "2026-12-06T05:00:00+00:00",
      "from_stop_order": 1,
      "to_stop_order": 4,
      "travel_date": "2026-12-06",
      "travel_time_minutes": 270,
      "available_seat_count": 4
    }
  ]
}
```

## Get Vehicle Seats

**Method:** `GET`

**Endpoint:** `https://ebfunimhaflkhyjdaysp.supabase.co/functions/v1/get-vehicle-seats?vehicle_id=40000000-0000-4000-8000-000000000001&trip_id=50000000-0000-4000-8000-000000000001&from_stop_order=1&to_stop_order=4&travel_date=2026-12-06`

## Operator Vehicles

All requests require `Authorization: Bearer <access_token>` for an active operator member whose role has the `vehicles.manage` permission. `seat_count` must match a row in `vehicle_layouts`; duplicate plate numbers within an operator are rejected.

**Base endpoint:** `https://ebfunimhaflkhyjdaysp.supabase.co/functions/v1/operator-vehicles`

### Add a vehicle

**Method:** `POST`

```json
{
  "operator_id": "20000000-0000-4000-8000-000000000001",
  "plate_no": "WB-73A-1002",
  "seat_count": 10
}
```

**Response:** `{ "vehicle": { "id": "...", "operator_id": "...", "plate_no": "WB-73A-1002", "seat_count": 10 } }`

### Update a vehicle

**Method:** `PATCH`

**Endpoint:** `https://ebfunimhaflkhyjdaysp.supabase.co/functions/v1/operator-vehicles?vehicle_id=<vehicle_uuid>`

Send `plate_no` and `seat_count` in the JSON body. The response is `{ "vehicle": { "id": "...", "operator_id": "...", "plate_no": "...", "seat_count": 10 } }`.

### List an operator's vehicles

**Method:** `GET`

**Endpoint:** `https://ebfunimhaflkhyjdaysp.supabase.co/functions/v1/operator-vehicles?operator_id=<operator_uuid>`

**Response:** `{ "vehicles": [{ "id": "...", "operator_id": "...", "plate_no": "WB-73A-1002", "seat_count": 10 }] }`

### Delete a vehicle

**Method:** `DELETE`

**Endpoint:** `https://ebfunimhaflkhyjdaysp.supabase.co/functions/v1/operator-vehicles?vehicle_id=<vehicle_uuid>`

**Response:** `{ "deleted": true }`. A vehicle referenced by existing trips cannot be deleted.

## Create Booking

**Method:** `POST`

**Endpoint:** `https://ebfunimhaflkhyjdaysp.supabase.co/functions/v1/create-booking`

**Request:**

```json
{
    "booking_id": "2bba7587-d2dd-49e2-b0b3-58b75d0b69f1",
    "upi_transaction_id": "123456789012"
}
```

**Response**

```json 
{
    "booking_id": "2bba7587-d2dd-49e2-b0b3-58b75d0b69f1",
    "booking_status": "confirmed",
    "payment_status": "submitted"
}
```

## Submit Booking Payment

**Method:** `POST`

**Endpoint:** https://ebfunimhaflkhyjdaysp.supabase.co/functions/v1/submit-booking-payment

**Request:**
```json
{
    "booking_id": "2bba7587-d2dd-49e2-b0b3-58b75d0b69f1",
    "upi_transaction_id": "123456789012"
}
```

**Response**
```json
{
    "booking_id": "2bba7587-d2dd-49e2-b0b3-58b75d0b69f1",
    "booking_status": "confirmed",
    "payment_status": "submitted"
}
```
