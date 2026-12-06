/*
  Warnings:

  - A unique constraint covering the columns `[master_product_id,region_code,version]` on the table `sync_jobs` will be added. If there are existing duplicate values, this will fail.

*/
-- AlterTable
ALTER TABLE "sync_jobs" ADD COLUMN     "event_id" TEXT;

-- CreateIndex
CREATE UNIQUE INDEX "sync_jobs_master_product_id_region_code_version_key" ON "sync_jobs"("master_product_id", "region_code", "version");
