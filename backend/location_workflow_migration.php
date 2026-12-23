<?php
// Additive, repeatable migration for existing PKLify databases.
function ensureLocationWorkflowColumns(PDO $pdo): void {
 $columns = [
  'p2_placements' => [
   'kontak_nama' => "VARCHAR(150) NOT NULL DEFAULT ''",
   'kontak_telepon' => "VARCHAR(30) NOT NULL DEFAULT ''",
  ],
  'p2_location_requests' => [
   'kontak_nama' => "VARCHAR(150) NOT NULL DEFAULT ''",
   'kontak_telepon' => "VARCHAR(30) NOT NULL DEFAULT ''",
   'work_days' => "VARCHAR(20) NOT NULL DEFAULT '1,2,3,4,5'",
   'start_time' => "TIME NOT NULL DEFAULT '08:00:00'",
   'end_time' => "TIME NOT NULL DEFAULT '16:00:00'",
  ],
 ];
 $check = $pdo->prepare('SELECT 1 FROM INFORMATION_SCHEMA.COLUMNS WHERE TABLE_SCHEMA=DATABASE() AND TABLE_NAME=? AND COLUMN_NAME=?');
 foreach ($columns as $table => $definitions) {
  foreach ($definitions as $column => $definition) {
   $check->execute([$table, $column]);
   if (!$check->fetchColumn()) {
    $pdo->exec("ALTER TABLE `$table` ADD COLUMN `$column` $definition");
   }
  }
 }
}
