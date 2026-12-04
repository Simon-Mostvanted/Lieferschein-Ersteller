-- =====================================================================
-- Update-02: Zugang zur Lieferschein-Maske ohne zweiten Faktor
-- =====================================================================
-- Im Supabase SQL-Editor ausführen. Wiederholbar.
--
-- WARUM:
-- Seit dem Sicherheitscheck vom 24.11.2026 prüfen Maske und Edge
-- Function über `personal.hat_zugriff('lager','nutzen')`. Diese Funktion
-- verlangt bei Rollen mit MFA-Pflicht (GF, Admin) einen bestätigten
-- zweiten Faktor:
--
--   and (not r.mfa_pflicht or coalesce(auth.jwt() ->> 'aal','aal1') = 'aal2')
--
-- Die Lieferschein-Maske kennt den zweiten Faktor aber nicht - sie
-- meldet mit Initialen + PIN an, und das ist immer `aal1`. Für GF und
-- Admin greift damit KEIN Recht: Die Namensliste kam leer zurück und die
-- Lexware-Funktion hätte anschließend ebenso abgewiesen. Die Kollegen
-- mit den Rollen Produktion, Vertrieb/Beratung, Lager/Einkauf und
-- Büro/Assistenz waren nie betroffen - die haben keine MFA-Pflicht.
--
-- ENTSCHEIDUNG (Simon, 04.12.2026): Der zweite Faktor entfällt an dieser
-- Stelle. Hier liegen keine sensiblen Daten, und wenn die Maske später
-- in den Hub wandert, gilt dort ohnehin dessen Anmeldung.
--
-- WAS HIER PASSIERT:
-- Eine eigene Prüffunktion, die dasselbe tut wie `personal.hat_zugriff`
-- - nur ohne die MFA-Bedingung. Die Rollenprüfung bleibt: Wer kein
-- `lager: nutzen` hat, kommt weiterhin nicht hinein. Das betrifft die
-- Rollen `Testzugang` (nur lesen) und `Werkstattbildschirm` (nur
-- Taktplan), die beide nichts in Lexware anlegen sollen.
--
-- Am Rechtemodell des Hubs wird NICHTS geändert. `personal.hat_zugriff`
-- bleibt wie sie ist, mit zweitem Faktor; alle anderen Anwendungen
-- merken davon nichts. Wandert die Maske in den Hub, kann die Funktion
-- hier ersatzlos gelöscht werden.
--
-- ZUSAMMEN MIT: edge-function/lieferschein/index.ts (ruft ab sofort
-- diese Funktion statt `personal.hat_zugriff`). Erst das SQL, dann die
-- Funktion neu einspielen.
-- =====================================================================


-- ---------------------------------------------------------------------
-- 1. Die Prüffunktion
-- ---------------------------------------------------------------------
-- `security definer`, weil normale Rollen das Schema `personal` nicht
-- lesen dürfen. `search_path = ''` verhindert, dass untergeschobene
-- Objekte aufgelöst werden - deshalb ist unten alles voll qualifiziert.
create or replace function lieferscheine.darf_lieferscheine()
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1
      from personal.mitarbeiter m
      join personal.modul_rechte mr
        on mr.rolle_id = m.rolle_id
       and mr.modul = 'lager'::personal.modul
     where m.auth_user_id = auth.uid()
       and m.status = 'aktiv'::personal.mitarbeiter_status
       and mr.zugriff >= 'nutzen'::personal.zugriffsstufe
  );
$$;

comment on function lieferscheine.darf_lieferscheine() is
  'Wie personal.hat_zugriff(''lager'',''nutzen''), aber ohne MFA-Bedingung. '
  'Nur für die Lieferschein-Maske, die keinen zweiten Faktor kennt. '
  'Entfällt, sobald die Maske im Hub läuft. Siehe Lieferschein-Update-02.sql.';

-- `anon` ausdrücklich entziehen: Das Setup-Skript hat für dieses Schema
-- einmal `alter default privileges ... grant all on functions to anon`
-- gesetzt. Neue Funktionen sind dadurch sofort für Unangemeldete
-- aufrufbar - ein `revoke from public` allein genügt hier NICHT, weil
-- anon das Recht einzeln bekommen hat.
revoke all on function lieferscheine.darf_lieferscheine() from public;
revoke all on function lieferscheine.darf_lieferscheine() from anon;
grant execute on function lieferscheine.darf_lieferscheine() to authenticated;


-- ---------------------------------------------------------------------
-- 2. Namensliste wieder lesbar
-- ---------------------------------------------------------------------
-- Die Sicht `lieferscheine.mitarbeiter` liest mit den Rechten des
-- Aufrufers (security_invoker) aus `werkstatt.mitarbeiter`. Dort greift
-- seit dem 24.11. die Regel `lesen`, die über personal.hat_zugriff läuft
-- und damit den zweiten Faktor verlangt.
--
-- Die bestehende Regel wird NICHT angefasst. Stattdessen kommt eine
-- zweite daneben: Postgres verknüpft mehrere erlaubende Regeln mit ODER,
-- die Werkstatt-Anwendung behält also ihre eigene unverändert. Erweitert
-- wird der Zugriff nur für genau den Personenkreis, der ohnehin schon
-- `lager: nutzen` hat.
drop policy if exists mitarbeiter_lieferscheinmaske on werkstatt.mitarbeiter;
create policy mitarbeiter_lieferscheinmaske on werkstatt.mitarbeiter
  for select to authenticated
  using (lieferscheine.darf_lieferscheine());

grant select on lieferscheine.mitarbeiter to authenticated;


-- ---------------------------------------------------------------------
-- 3. Protokoll lesen und schreiben
-- ---------------------------------------------------------------------
-- Dieselbe Erweiterung für das eigene Protokoll der Maske. Auch hier
-- additiv: vorhandene Regeln bleiben, wie sie sind.
drop policy if exists lieferschein_log_lieferscheinmaske on lieferscheine.lieferschein_log;
create policy lieferschein_log_lieferscheinmaske on lieferscheine.lieferschein_log
  for all to authenticated
  using (lieferscheine.darf_lieferscheine())
  with check (lieferscheine.darf_lieferscheine());

grant select, insert on lieferscheine.lieferschein_log to authenticated;


-- ---------------------------------------------------------------------
-- 4. Kontrolle
-- ---------------------------------------------------------------------
-- Zeigt, was jetzt auf den beiden Tabellen liegt. Erwartet werden die
-- bestehenden Regeln PLUS die beiden neuen `*_lieferscheinmaske`.
select schemaname || '.' || tablename as tabelle,
       policyname                      as regel,
       cmd                             as fuer,
       array_to_string(roles, ', ')    as rollen
  from pg_policies
 where (schemaname = 'werkstatt'     and tablename = 'mitarbeiter')
    or (schemaname = 'lieferscheine' and tablename = 'lieferschein_log')
 order by 1, 2;
