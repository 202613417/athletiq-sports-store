# AthletiQ
An INT424 sports equipment store for a UAE audience. Student team: Muhammad Faisal (202613417), Youssif Emad (202311744), and Omar Jassim (202310731).
## Run
Serve the repository root with python3 -m http.server 8000 and open localhost:8000. The browser requires internet access for the Supabase client and hosted project. All prices are AED. Product illustrations are original vector artwork.
## Features
Database-driven sports catalogue, combined plain-language search, registration, favourites, profile editing, persistent basket, simulated checkout, order history and management-only analytics.
## Database
Run database/database.sql once in a fresh Supabase project. Set js/client.js to the project URL and publishable key. Configure Auth site and redirect URLs for the deployed origin. A trusted project administrator can add a verified Auth user ID to private.managers for read-only aggregate reporting.
Category groups products. Customers link to Auth users. Orders belong to a customer. Order items connect orders and products and retain the purchase price. Favourites belong to the signed-in user. Checkout validates inventory and uses a transaction and request ID to handle retries.
## Deployment
Publish the main branch root with GitHub Pages.
Repository: https://github.com/202613417/athletiq-sports-store
Pages address: https://202613417.github.io/athletiq-sports-store/

