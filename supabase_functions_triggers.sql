-- ============================================
-- SMART ZAMBIA DATABASE FUNCTIONS & TRIGGERS
-- Helper functions and automated triggers
-- ============================================

-- ============================================
-- PROFILE CREATION TRIGGER
-- Automatically creates profile when user signs up
-- ============================================

-- Function to handle new user profile creation
CREATE OR REPLACE FUNCTION handle_new_user()
RETURNS TRIGGER AS $$
BEGIN
  INSERT INTO public.profiles (id, username, full_name, xp_points, level)
  VALUES (
    NEW.id,
    COALESCE(NEW.raw_user_meta_data->>'username', split_part(NEW.email, '@', 1)),
    COALESCE(NEW.raw_user_meta_data->>'full_name', split_part(NEW.email, '@', 1)),
    0,
    1
  );
  
  -- Assign default role (international_tourist)
  INSERT INTO public.user_roles (user_id, role, granted_by)
  VALUES (NEW.id, 'international_tourist', NEW.id);
  
  RETURN NEW;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

-- Trigger to call the function on new user signup
CREATE TRIGGER on_auth_user_created
  AFTER INSERT ON auth.users
  FOR EACH ROW EXECUTE FUNCTION handle_new_user();

-- ============================================
-- XP CALCULATION FUNCTIONS
-- ============================================

-- Function to calculate level based on XP
CREATE OR REPLACE FUNCTION calculate_level(xp INTEGER)
RETURNS INTEGER AS $$
BEGIN
  RETURN FLOOR(1 + (xp / 100)^(1/2));
END;
$$ LANGUAGE plpgsql IMMUTABLE;

-- Function to award XP and update level
CREATE OR REPLACE FUNCTION award_xp(user_id UUID, xp_amount INTEGER)
RETURNS VOID AS $$
BEGIN
  UPDATE public.profiles
  SET 
    xp_points = xp_points + xp_amount,
    level = calculate_level(xp_points + xp_amount),
    updated_at = NOW()
  WHERE id = user_id;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

-- ============================================
-- STREAK CALCULATION FUNCTIONS
-- ============================================

-- Function to update login streak
CREATE OR REPLACE FUNCTION update_login_streak(user_id UUID)
RETURNS VOID AS $$
DECLARE
  last_login_date TIMESTAMPTZ;
  current_date DATE := CURRENT_DATE;
BEGIN
  SELECT last_login INTO last_login_date
  FROM public.profiles
  WHERE id = user_id;
  
  -- If never logged in before, set streak to 1
  IF last_login_date IS NULL THEN
    UPDATE public.profiles
    SET login_streak = 1, last_login = NOW()
    WHERE id = user_id;
  -- If logged in yesterday, increment streak
  ELSIF last_login_date::date = current_date - INTERVAL '1 day' THEN
    UPDATE public.profiles
    SET login_streak = login_streak + 1, last_login = NOW()
    WHERE id = user_id;
  -- If logged in today, don't change streak
  ELSIF last_login_date::date = current_date THEN
    UPDATE public.profiles
    SET last_login = NOW()
    WHERE id = user_id;
  -- If missed a day, reset streak to 1
  ELSE
    UPDATE public.profiles
    SET login_streak = 1, last_login = NOW()
    WHERE id = user_id;
  END IF;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

-- ============================================
-- CHECK-IN TRIGGER
-- Automatically awards XP on check-in
-- ============================================

-- Function to handle check-in XP awarding
CREATE OR REPLACE FUNCTION handle_check_in_xp()
RETURNS TRIGGER AS $$
BEGIN
  -- Award XP for check-in
  PERFORM award_xp(NEW.user_id, NEW.xp_awarded);
  
  -- Update login streak
  PERFORM update_login_streak(NEW.user_id);
  
  -- Check for streak achievements
  PERFORM check_streak_achievements(NEW.user_id);
  
  RETURN NEW;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

-- Trigger to call the function on new check-in
CREATE TRIGGER on_check_in_created
  AFTER INSERT ON public.check_ins
  FOR EACH ROW EXECUTE FUNCTION handle_check_in_xp();

-- ============================================
-- ACHIEVEMENT CHECKING FUNCTIONS
-- ============================================

-- Function to check and unlock streak achievements
CREATE OR REPLACE FUNCTION check_streak_achievements(user_id UUID)
RETURNS VOID AS $$
DECLARE
  current_streak INTEGER;
BEGIN
  SELECT login_streak INTO current_streak
  FROM public.profiles
  WHERE id = user_id;
  
  -- Check for 7-day streak achievement
  IF current_streak >= 7 THEN
    INSERT INTO public.user_achievements (user_id, achievement_id)
    SELECT user_id, id FROM public.achievements WHERE code = 'streak_7'
    ON CONFLICT (user_id, achievement_id) DO NOTHING;
  END IF;
  
  -- Check for 30-day streak achievement
  IF current_streak >= 30 THEN
    INSERT INTO public.user_achievements (user_id, achievement_id)
    SELECT user_id, id FROM public.achievements WHERE code = 'streak_30'
    ON CONFLICT (user_id, achievement_id) DO NOTHING;
  END IF;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

-- Function to check and unlock XP-based achievements
CREATE OR REPLACE FUNCTION check_xp_achievements(user_id UUID)
RETURNS VOID AS $$
DECLARE
  current_xp INTEGER;
BEGIN
  SELECT xp_points INTO current_xp
  FROM public.profiles
  WHERE id = user_id;
  
  -- Check for explorer achievement (5 destinations viewed)
  -- This would need to be called when destinations are viewed
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

-- ============================================
-- COMMISSION CALCULATION FUNCTION
-- ============================================

-- Function to calculate and record commission
CREATE OR REPLACE FUNCTION calculate_commission(booking_id UUID)
RETURNS VOID AS $$
DECLARE
  booking_record RECORD;
  commission_rate DECIMAL(5, 2) := 10.00; -- 10% default commission
  commission_amount DECIMAL(10, 2);
BEGIN
  SELECT * INTO booking_record
  FROM public.bookings
  WHERE id = booking_id;
  
  -- Calculate commission amount
  commission_amount := booking_record.total_price * (commission_rate / 100);
  
  -- Record commission if tour guide is assigned
  IF booking_record.tour_guide_id IS NOT NULL THEN
    INSERT INTO public.commissions (tour_guide_id, booking_id, commission_amount, commission_rate)
    VALUES (
      booking_record.tour_guide_id,
      booking_id,
      commission_amount,
      commission_rate
    );
  END IF;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

-- ============================================
-- UPDATED_AT TRIGGER
-- Automatically updates updated_at timestamp
-- ============================================

-- Function to update updated_at timestamp
CREATE OR REPLACE FUNCTION update_updated_at_column()
RETURNS TRIGGER AS $$
BEGIN
  NEW.updated_at = NOW();
  RETURN NEW;
END;
$$ LANGUAGE plpgsql;

-- Create triggers for tables with updated_at columns
CREATE TRIGGER update_profiles_updated_at BEFORE UPDATE ON public.profiles
  FOR EACH ROW EXECUTE FUNCTION update_updated_at_column();

CREATE TRIGGER update_destinations_updated_at BEFORE UPDATE ON public.destinations
  FOR EACH ROW EXECUTE FUNCTION update_updated_at_column();

CREATE TRIGGER update_bookings_updated_at BEFORE UPDATE ON public.bookings
  FOR EACH ROW EXECUTE FUNCTION update_updated_at_column();

CREATE TRIGGER update_reviews_updated_at BEFORE UPDATE ON public.reviews
  FOR EACH ROW EXECUTE FUNCTION update_updated_at_column();

CREATE TRIGGER update_trip_plans_updated_at BEFORE UPDATE ON public.trip_plans
  FOR EACH ROW EXECUTE FUNCTION update_updated_at_column();

-- ============================================
-- HELPER VIEWS
-- ============================================

-- View for user dashboard statistics
CREATE OR REPLACE VIEW user_dashboard_stats AS
SELECT 
  p.id as user_id,
  p.username,
  p.xp_points,
  p.level,
  p.login_streak,
  p.total_bookings,
  p.total_reviews,
  COUNT(DISTINCT c.id) as total_check_ins,
  COUNT(DISTINCT ua.achievement_id) as total_achievements,
  COUNT(DISTINCT f.destination_id) as total_favorites
FROM public.profiles p
LEFT JOIN public.check_ins c ON p.id = c.user_id
LEFT JOIN public.user_achievements ua ON p.id = ua.user_id
LEFT JOIN public.favorites f ON p.id = f.user_id
GROUP BY p.id, p.username, p.xp_points, p.level, p.login_streak, p.total_bookings, p.total_reviews;

-- View for destination statistics
CREATE OR REPLACE VIEW destination_stats AS
SELECT 
  d.id,
  d.name,
  d.province,
  d.category,
  d.featured,
  COUNT(DISTINCT b.id) as total_bookings,
  COUNT(DISTINCT r.id) as total_reviews,
  COALESCE(AVG(r.rating), 0) as average_rating,
  COUNT(DISTINCT c.id) as total_check_ins
FROM public.destinations d
LEFT JOIN public.bookings b ON d.id = b.destination_id
LEFT JOIN public.reviews r ON d.id = r.destination_id
LEFT JOIN public.check_ins c ON d.id = c.destination_id
GROUP BY d.id, d.name, d.province, d.category, d.featured;

-- ============================================
-- SUCCESS MESSAGE
-- ============================================
SELECT 'Smart Zambia database functions and triggers created successfully!' as message;