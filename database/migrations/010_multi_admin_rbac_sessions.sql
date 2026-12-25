-- Migration 010: Multi-Admin Accounts, Custom Module Permissions,
-- Isolated Multi-Session Tracking & Enhanced Audit Logs

USE tripmitra_db;

-- Add username + custom permissions JSON to `admins` and support `api_admin` role
ALTER TABLE admins
  MODIFY COLUMN admin_role ENUM('super_admin', 'content_admin', 'support_admin', 'api_admin') NOT NULL DEFAULT 'content_admin';
