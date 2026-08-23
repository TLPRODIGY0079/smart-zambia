-- ============================================
-- SMART ZAMBIA SAMPLE DATA
-- Initial data for testing and development
-- ============================================

-- ============================================
-- SAMPLE DESTINATIONS
-- ============================================
INSERT INTO public.destinations (name, slug, description, province, category, latitude, longitude, featured, price_usd, price_zmw, local_discount_percentage, image_urls, secrets) VALUES
('Victoria Falls', 'victoria-falls', 'One of the Seven Natural Wonders of the World, featuring spectacular waterfalls and diverse wildlife.', 'Southern', 'Natural Wonder', -17.9243, 25.8567, true, 50.00, 800.00, 20, ARRAY['https://example.com/victoria-falls-1.jpg', 'https://example.com/victoria-falls-2.jpg'], '{"easter_egg": "Try viewing during full moon for lunar rainbow", "secret_path": "Hidden trail to Devils Pool requires early booking"}'::jsonb),
('Lower Zambezi National Park', 'lower-zambezi-national-park', 'Premier wildlife destination with excellent game viewing and river activities.', 'Lusaka', 'National Park', -15.5167, 30.2667, true, 75.00, 1200.00, 15, ARRAY['https://example.com/zambezi-1.jpg', 'https://example.com/zambezi-2.jpg'], '{"easter_egg": "Sunset boat rides reveal hidden wildlife", "secret_camp": "Remote bush camps available for extended stays"}'::jsonb),
('South Luangwa National Park', 'south-luangwa-national-park', 'Famous for walking safaris and high concentration of leopards.', 'Eastern', 'National Park', -13.3167, 31.5833, true, 80.00, 1280.00, 15, ARRAY['https://example.com/luangwa-1.jpg', 'https://example.com/luangwa-2.jpg'], '{"easter_egg": "Night drives offer unique predator sightings", "secret_spot": "Hidden lagoon perfect for photography"}'::jsonb),
('Kafue National Park', 'kafue-national-park', 'Zambia\'s largest national park with diverse ecosystems and rare antelope species.', 'Central', 'National Park', -14.7833, 25.9167, false, 60.00, 960.00, 20, ARRAY['https://example.com/kafue-1.jpg'], '{"easter_egg": "Busanga Plains are best visited in dry season", "secret_trail": "Guided walks to secret waterfalls"}'::jsonb),
('Livingstone Museum', 'livingstone-museum', 'Zambia\'s oldest and largest museum showcasing the country\'s rich history and culture.', 'Southern', 'Cultural Site', -17.8467, 25.8517, false, 10.00, 160.00, 25, ARRAY['https://example.com/museum-1.jpg'], '{"easter_egg": "Ask about the secret collection room", "hidden_artifact": "Ancient copper cross displayed on request"}'::jsonb),
('Lake Kariba', 'lake-kariba', 'Massive man-made lake perfect for fishing, water sports, and relaxation.', 'Southern', 'Water Body', -16.5167, 28.8000, true, 45.00, 720.00, 20, ARRAY['https://example.com/kariba-1.jpg', 'https://example.com/kariba-2.jpg'], '{"easter_egg": "Houseboat rentals at sunset are magical", "secret_island": "Chete Island has ancient rock art"}'::jsonb),
('Mosi-oa-Tunya National Park', 'mosi-oa-tunya-national-park', 'Home to Victoria Falls and diverse wildlife including white rhinos.', 'Southern', 'National Park', -17.9243, 25.8567, true, 40.00, 640.00, 20, ARRAY['https://example.com/mosi-1.jpg'], '{"easter_egg": "Rhino tracking walks available at dawn", "secret_viewpoint": "Hidden overlook above the falls"}'::jsonb),
('Shiwa Ngandu', 'shiwa-ngandu', 'Historic estate with English manor house and beautiful gardens in remote wilderness.', 'Muchinga', 'Historical Site', -10.7167, 31.0833, false, 35.00, 560.00, 25, ARRAY['https://example.com/shiwa-1.jpg'], '{"easter_egg": "The estate has secret tunnels from colonial era", "hidden_garden": "Lost garden rediscovered in 2010"}'::jsonb),
('Kasanka National Park', 'kasanka-national-park', 'Famous for the world\'s largest mammal migration - fruit bats.', 'Central', 'National Park', -12.5333, 30.2333, false, 55.00, 880.00, 15, ARRAY['https://example.com/kasanka-1.jpg'], '{"easter_egg": "Bat migration occurs November-December", "secret_hide": "Tree platforms for bat viewing"}'::jsonb),
('Nsumbu National Park', 'nsumbu-national-park', 'Remote wilderness on Lake Tanganyika with pristine beaches and diving.', 'Northern', 'National Park', -8.4667, 30.7333, false, 70.00, 1120.00, 10, ARRAY['https://example.com/nsumbu-1.jpg'], '{"easter_egg": "Hidden diving spots with shipwrecks", "secret_beach": "Beach accessible only by boat"}'::jsonb)
ON CONFLICT (slug) DO NOTHING;

-- ============================================
-- ADDITIONAL ACHIEVEMENTS
-- ============================================
INSERT INTO public.achievements (code, name, description, xp_reward, badge_tier) VALUES
('first_check_in', 'First Check-In', 'Check in at your first destination', 15, 'bronze'),
('check_in_master', 'Check-In Master', 'Check in at 10 different destinations', 100, 'silver'),
('civic_hero', 'Civic Hero', 'Submit your first civic report', 25, 'bronze'),
('review_master', 'Review Master', 'Write 10 reviews', 100, 'silver'),
('trip_planner', 'Trip Planner', 'Create your first trip plan', 20, 'bronze'),
('social_butterfly', 'Social Butterfly', 'Share a trip plan publicly', 30, 'bronze'),
('collector', 'Collector', 'Add 10 destinations to favorites', 50, 'silver'),
('early_bird', 'Early Bird', 'Book a trip 30 days in advance', 40, 'bronze'),
('night_owl', 'Night Owl', 'Use the app after midnight', 10, 'bronze'),
('explorer_zambia', 'Zambia Explorer', 'Visit destinations in 5 different provinces', 150, 'gold')
ON CONFLICT (code) DO NOTHING;

-- ============================================
-- CIVIC REPORT TYPES
-- These are example types for civic reports
-- Note: You can modify these based on actual civic engagement needs
-- ============================================

-- Note: Civic reports are created by users dynamically, but here are some reference types
-- that can be used in the application UI for categorization:
-- Types: infrastructure, environment, safety, health, education, community

-- ============================================
-- SAMPLE TOUR GUIDE APPLICATION TEMPLATE
-- This shows the structure for tour guide applications
-- ============================================

-- Note: Applications are created by users through the UI
-- Example credentials JSON structure:
-- {
--   "license_number": "TG-2023-001",
--   "license_expiry": "2025-12-31",
--   "specializations": ["wildlife", "cultural", "adventure"],
--   "languages": ["English", "Bemba", "Nyanja"],
--   "regions": ["Southern", "Lusaka", "Eastern"]
-- }

-- ============================================
-- HELPER QUERIES FOR VERIFICATION
-- ============================================

-- Check if all tables were created successfully
SELECT 
  'tables' as check_type,
  COUNT(*) as count
FROM information_schema.tables 
WHERE table_schema = 'public' 
AND table_name IN (
  'profiles', 'user_roles', 'destinations', 'bookings', 'reviews',
  'check_ins', 'achievements', 'user_achievements', 'trip_plans',
  'favorites', 'search_history', 'notifications', 'chat_messages',
  'tour_guide_applications', 'commissions', 'civic_reports', 'admin_audit_log'
);

-- Check if RLS is enabled on all tables
SELECT 
  'rls_enabled' as check_type,
  COUNT(*) as count
FROM information_schema.tables 
WHERE table_schema = 'public' 
AND table_name IN (
  'profiles', 'user_roles', 'destinations', 'bookings', 'reviews',
  'check_ins', 'achievements', 'user_achievements', 'trip_plans',
  'favorites', 'search_history', 'notifications', 'chat_messages',
  'tour_guide_applications', 'commissions', 'civic_reports', 'admin_audit_log'
)
AND EXISTS (
  SELECT 1 FROM pg_class c
  JOIN pg_namespace n ON c.relnamespace = n.oid
  WHERE n.nspname = 'public'
  AND c.relname = information_schema.tables.table_name
  AND c.relrowsecurity = true
);

-- Success message
SELECT 'Smart Zambia sample data inserted successfully!' as message;