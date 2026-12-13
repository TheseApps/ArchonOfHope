-- Reverse of up/0001_core.sql. Drop children before parents.
DROP TABLE IF EXISTS dbo.Link;
DROP TABLE IF EXISTS dbo.Node;
DROP TABLE IF EXISTS ref.Dimension;
DROP SCHEMA IF EXISTS ref;
