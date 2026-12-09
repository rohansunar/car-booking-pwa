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