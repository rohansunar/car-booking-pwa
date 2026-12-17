Customer Booked Tickets
1. Vehicle Break Down (Cancel Booking - Refund the Booking Amount | Replace by Another )
2. Trip replace with Different Vehcile
3. Trip Replace with different Route
4. Trip Break in Middle of Road



Applications
1. User land on Home Page -> Selects Source -> Selects Destination -> Choose Date -> Select Numbers of Passengers -> Search
2. View Available Seats -> Choose One or Multiple Seats -> Select Boarding & Dropping Points -> Check Seats Already Booked -> Fillup Customers Details -> Make Payment -> If Already Booked "Show Sorry, failed to confirm seat
Looks like this bus is sold out. Please select a different one" -> button View Other Vehcile

Add feature to get-vehicle-seats function on view seats are booked and which are not booked
Review Existing tables related to it if not compatible make the changes
Add Seed Data to show booked seat per vehicle
1. Avoid adding whole codebase in one file, make codebase testable review functions that resuseable
2. Add required codebase dont add extra codes that are not required
3. Dont break and update existing features
3. Add Comments to Explain Logics but Short and percise


Add feature to response result with one segment dont need all segment result for get-vehicle-seats

Add to feature retrieve result from get-vehicle-seats function fare price per seat according to segment fromStopOrder to toStopOrder


Update feature to view consolidated result get-vehicle-seats function
Scenario - Routes are from Segment 1 to 9
Customer A want to view seats availability from Segment 1 to Segment 2
Customer B want to view seats availability from Segment 1 to Segment 4
Customer C want to view seats availability from Segment 4 to Segment 9
If Someone have booked seats from Segment 2 to 9 then Customer B and C has not be available to book those seats

Review the previous trips_segment, trip_seat_fares seed data and tables
I believe segment for Point 1 - 4 will be following and fare for per seat will be stored in tables not addition of all the segment update codebase get-vehicle-seats function
Update seed data if required and table structured if required
1-4 
1-2
1-3
2-4
2-3
3-4

1. function/API to create/add operator single vehicle details
    1. add plate_no
    2. add seat_count that will pick from vehicle_layout
2. function/API to update operator single vehicle details
3. function/API to list operator's all vehicles
4. function/API to delete operator single vehicle


Create function to list , view for particular vehicle
1. Avoid adding whole codebase in one file, make codebase testable review functions that resuseable
2. Add required codebase dont add extra codes that are not required
3. Dont break and update existing features
4. Add Comments to Explain Logics but Short and percise
5. follow  operator-trips codebase style
6. Add APIs in APIs.md file


Add Features while trip details create for operator-trips function 
1. Auto Create trip_stops starting Point from  1 to 50 , Keep arrives_time 10:00 and departs_time 10:05 as default database
2. Auto Create trip_seat_fares data for all seat_count in vehicles table for trips_stops Point 1 to 50 , Example Point 1 to 50 there will be 5 fares for vehicles having seats of 5
3. Auto Create trip_seat_fares data for all seat_count in vehicles table for all trips_stops added for same trip.
4. When trip_stops data are created using operator-trip-stops auto create trip_seat_fares
Example 
When 2 is added in stop_order table 
For Point 1 to 2 - fare_price for each seats
For Point 2 to 50 - fare_price for each seats
if next stop_order 3 is added
For Point 1 to 3 - fare_price for each seats
For Point 2 to 3 - fare_price for each seats
For Point 3 to 50 - fare_price for each seats
Keep fare_price default as 100
This are my thoughts what do you think and also suggested me how handle to last trip_stops
as how many stops can be added by users for any trips i am thinking of adding as 50 so any other stops added will increament by 1


Add features
1. Users want to choose pick point and drop point when there travelling from Darjeeling to Siliguri
2. Note that this pick and drop point are different from locations
3. Also that this specified pick and drop point should be visible to when choose from and to locations no other pick and drop should be visible
4. before implementing let me know how table design will look like what will be the relationship with other tables



Add Feature in Admin Project
CRUD Location 
CRUD Location Points
Location in Dashboard 


add following features in bookride-web project for operator only 
1. Operator Login Google Oauth
2. Operator Dashboard Show No of Vehicles, No Of Bookings Future Dates
3. Menu to perform CRUD Operations for Vehicles, Trips , Stops , Trips Fares
4. Add human readable and easy understandable Data.
5. Follow the existing Folders and Files Structures
6. Add Reusable , scalable , debuggable , testable codebase


I have change and drop some columns , table 
Review the tables structure tables that dont exists 
and fix the issue to produce required
from , to , travelDate, minSeats will be provided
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
and update the codebase to be more human readable 