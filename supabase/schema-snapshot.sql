-- لقطة من هيكل الجداول كما صدّرها Supabase بتاريخ 2026-12-16 (قبل التعديلات)
-- للاطلاع فقط، لا تشغّله. التعديلات اللي صارت بعدها في مجلد migrations.
-- إضافات بعد اللقطة: جدول delivery_interests، عمود projects.status_reason،
-- قيد projects_status_check، ودوال: is_admin, guard_project_update, guard_order_update,
-- create_project_for_user, complete_my_project.

-- WARNING: This schema is for context only and is not meant to be run.
-- Table order and constraints may not be valid for execution.

CREATE TABLE public.projects (
  owner_user_id uuid,
  license_status text DEFAULT 'pending_license'::text CHECK (license_status = ANY (ARRAY['pending_license'::text, 'license_uploaded'::text, 'license_approved'::text, 'license_rejected'::text, 'suspended'::text])),
  license_uploaded_at timestamp with time zone,
  license_reviewed_at timestamp with time zone,
  rejection_reason text,
  trial_end_date timestamp with time zone,
  is_email_verified boolean DEFAULT false,
  is_featured boolean DEFAULT false,
  name_ar text NOT NULL,
  name_en text NOT NULL,
  emirate text NOT NULL,
  description_ar text,
  description_en text,
  long_description_ar text,
  long_description_en text,
  image text,
  category_ar text,
  category_en text,
  adra_license boolean DEFAULT false,
  coverage text DEFAULT 'الإمارة فقط'::text,
  is_paid boolean DEFAULT false,
  created_at timestamp with time zone DEFAULT now(),
  id bigint GENERATED ALWAYS AS IDENTITY NOT NULL,
  status text DEFAULT 'pending'::text,
  display_order integer DEFAULT 0,
  CONSTRAINT projects_pkey PRIMARY KEY (id),
  CONSTRAINT projects_owner_user_id_fkey FOREIGN KEY (owner_user_id) REFERENCES auth.users(id)
);
CREATE TABLE public.products (
  details_ar ARRAY,
  details_en ARRAY,
  project_id bigint,
  name_ar text NOT NULL,
  name_en text NOT NULL,
  description_ar text,
  description_en text,
  long_description_ar text,
  id text NOT NULL DEFAULT (gen_random_uuid())::text,
  long_description_en text,
  main_image text,
  category_ar text,
  category_en text,
  images ARRAY,
  price_ar text,
  price_en text,
  display_order integer DEFAULT 0,
  type_ar text,
  type_en text,
  CONSTRAINT products_pkey PRIMARY KEY (id),
  CONSTRAINT products_project_id_fkey FOREIGN KEY (project_id) REFERENCES public.projects(id)
);
CREATE TABLE public.deals (
  images ARRAY,
  project_id bigint,
  title_ar text NOT NULL,
  title_en text NOT NULL,
  description_ar text,
  description_en text,
  image text,
  badge_ar text,
  badge_en text,
  expiry_date text,
  id text NOT NULL DEFAULT (gen_random_uuid())::text,
  CONSTRAINT deals_pkey PRIMARY KEY (id),
  CONSTRAINT deals_project_id_fkey FOREIGN KEY (project_id) REFERENCES public.projects(id)
);
CREATE TABLE public.contacts (
  project_id bigint NOT NULL,
  whatsapp text,
  phone text,
  email text,
  instagram text,
  telegram text,
  snapchat text,
  tiktok text,
  facebook text,
  twitter text,
  website text,
  CONSTRAINT contacts_pkey PRIMARY KEY (project_id),
  CONSTRAINT contacts_project_id_fkey FOREIGN KEY (project_id) REFERENCES public.projects(id)
);
CREATE TABLE public.feedbacks (
  id bigint NOT NULL DEFAULT nextval('feedbacks_id_seq'::regclass),
  type text NOT NULL CHECK (type = ANY (ARRAY['report'::text, 'complaint'::text, 'suggestion'::text])),
  target_type text CHECK (target_type = ANY (ARRAY['project'::text, 'product'::text, 'general'::text])),
  target_id text,
  reporter_email text,
  message text NOT NULL,
  admin_notes text,
  resolved_at timestamp with time zone,
  status text DEFAULT 'pending'::text CHECK (status = ANY (ARRAY['pending'::text, 'reviewed'::text, 'resolved'::text, 'rejected'::text])),
  created_at timestamp with time zone DEFAULT now(),
  CONSTRAINT feedbacks_pkey PRIMARY KEY (id)
);
CREATE TABLE public.project_registrations (
  id bigint GENERATED ALWAYS AS IDENTITY NOT NULL,
  project_name text NOT NULL,
  emirate text NOT NULL,
  whatsapp text NOT NULL,
  instagram text,
  category text NOT NULL,
  description text,
  admin_notes text,
  ip text,
  created_at timestamp with time zone DEFAULT now(),
  status text DEFAULT 'pending'::text CHECK (status = ANY (ARRAY['pending'::text, 'approved'::text, 'rejected'::text])),
  CONSTRAINT project_registrations_pkey PRIMARY KEY (id)
);
CREATE TABLE public.product_variants (
  product_id text,
  label_ar text NOT NULL,
  label_en text NOT NULL,
  price_ar text,
  price_en text,
  id uuid NOT NULL DEFAULT gen_random_uuid(),
  is_default boolean DEFAULT false,
  CONSTRAINT product_variants_pkey PRIMARY KEY (id),
  CONSTRAINT product_variants_product_id_fkey FOREIGN KEY (product_id) REFERENCES public.products(id)
);
CREATE TABLE public.admin_order_logs (
  status text DEFAULT 'جديد'::text,
  order_number text NOT NULL,
  project_id bigint NOT NULL,
  project_name text NOT NULL,
  customer_session text NOT NULL,
  customer_whatsapp text NOT NULL,
  items jsonb NOT NULL,
  total_price text,
  id uuid NOT NULL DEFAULT gen_random_uuid(),
  created_at timestamp with time zone DEFAULT now(),
  CONSTRAINT admin_order_logs_pkey PRIMARY KEY (id)
);
CREATE TABLE public.project_license_requests (
  id bigint GENERATED ALWAYS AS IDENTITY NOT NULL,
  project_id bigint,
  license_file_url text NOT NULL,
  admin_notes text,
  status text DEFAULT 'pending'::text CHECK (status = ANY (ARRAY['pending'::text, 'approved'::text, 'rejected'::text])),
  created_at timestamp with time zone DEFAULT now(),
  updated_at timestamp with time zone DEFAULT now(),
  CONSTRAINT project_license_requests_pkey PRIMARY KEY (id),
  CONSTRAINT project_license_requests_project_id_fkey FOREIGN KEY (project_id) REFERENCES public.projects(id)
);
CREATE TABLE public.support_tickets (
  id bigint GENERATED ALWAYS AS IDENTITY NOT NULL,
  project_id bigint NOT NULL,
  subject text NOT NULL,
  message text NOT NULL,
  admin_reply text,
  status text DEFAULT 'open'::text CHECK (status = ANY (ARRAY['open'::text, 'in_progress'::text, 'closed'::text])),
  created_at timestamp with time zone DEFAULT now(),
  updated_at timestamp with time zone DEFAULT now(),
  CONSTRAINT support_tickets_pkey PRIMARY KEY (id),
  CONSTRAINT support_tickets_project_id_fkey FOREIGN KEY (project_id) REFERENCES public.projects(id)
);
CREATE TABLE public.admin_users (
  user_id uuid NOT NULL,
  created_at timestamp with time zone DEFAULT now(),
  CONSTRAINT admin_users_pkey PRIMARY KEY (user_id),
  CONSTRAINT admin_users_user_id_fkey FOREIGN KEY (user_id) REFERENCES auth.users(id)
);