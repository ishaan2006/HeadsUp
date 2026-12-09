# Query module integration

Add every Swift file in Query/ to the **HeadsUp app target** and
ios/HeadsUpTests/Query/QueryLogicTests.swift to the **HeadsUpTests target**.
Do not add a second app target. The module implements the existing
ObjectQueryController interface and takes a retained DepthSnapshot; it does
not access ARSession or retain an ARFrame.

Create LocalObjectQueryController(baseURL:) from the app's configured trusted
LAN base URL (for example http://192.168.1.20:8000) and call
query(snapshot:) only from the explicit handheld query action using the
snapshot captured for that tap. Bind ObjectQueryOutcome to the app's existing
speech path so local alerts keep their priority. .networkUnavailable means
request, HTTP response, image encoding, or response contract failed;
.noConfidentDetection means a valid response had no box over the confidence
threshold. .identified currently carries the strongest result, with direction
or distance explicitly unavailable when those measurements fail.

Request equivalent for a saved, consent-approved JPEG:

    curl -X POST -H 'Content-Type: image/jpeg' --data-binary @query.jpg http://127.0.0.1:8000/detect

The image encoder does not persist the JPEG. It rotates the retained camera
buffer to upright orientation and uniformly resizes the full image without
cropping, keeping the matching inverse coordinate transform for response boxes.
