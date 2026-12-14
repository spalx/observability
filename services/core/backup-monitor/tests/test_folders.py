from datetime import UTC, datetime, timedelta

from backup_monitor.config import Rules
from backup_monitor.folders import StoredObject, summarize

NOW = datetime(2026, 12, 14, 12, 0, tzinfo=UTC)


def stored(key, hours_ago, size):
    return StoredObject(key=key, last_modified=NOW - timedelta(hours=hours_ago), size=size)


def by_folder(backups):
    return {backup.folder: backup for backup in backups}


def test_a_folder_reports_its_newest_object_and_the_size_of_the_one_before_it():
    objects = [
        stored("alpha/orders/1.sql.gz", 24, 40_000_000),
        stored("alpha/orders/3.sql.gz", 0.5, 40_000),
        stored("alpha/orders/2.sql.gz", 12, 39_000_000),
    ]

    [backup] = summarize(objects, Rules())

    assert backup.folder == "alpha/orders"
    assert backup.product == "alpha"
    assert backup.last_modified == NOW - timedelta(hours=0.5)
    assert backup.last_size == 40_000
    assert backup.previous_size == 39_000_000


def test_a_folder_with_one_object_has_no_previous_size():
    [backup] = summarize([stored("alpha/orders/1.sql.gz", 1, 10)], Rules())

    assert backup.previous_size is None


def test_every_folder_is_found_without_configuration_at_any_depth():
    objects = [
        stored("alpha/orders/1.sql.gz", 1, 10),
        stored("beta/uploads/1.tar.gz.age", 1, 10),
        stored("gamma/nested/db/1.sql.gz", 1, 10),
    ]

    assert set(by_folder(summarize(objects, Rules()))) == {"alpha/orders", "beta/uploads", "gamma/nested/db"}


def test_objects_at_the_bucket_root_and_folder_markers_are_not_backups():
    objects = [stored("README.txt", 1, 10), stored("alpha/orders/", 1, 0)]

    assert summarize(objects, Rules()) == []


def test_an_ignored_folder_is_not_reported():
    objects = [stored("alpha/old-reports/1.sql.gz", 1, 10), stored("alpha/orders/1.sql.gz", 1, 10)]

    backups = summarize(objects, Rules(ignore=["alpha/old-*"]))

    assert set(by_folder(backups)) == {"alpha/orders"}


def test_the_allowed_age_is_13_hours_unless_a_pattern_gives_the_folder_another():
    objects = [stored("alpha/orders/1.sql.gz", 1, 10), stored("beta/uploads/1.tar.gz", 1, 10)]
    rules = Rules(max_age={"*/uploads": timedelta(hours=25)})

    backups = by_folder(summarize(objects, rules))

    assert backups["alpha/orders"].max_age == timedelta(hours=13)
    assert backups["beta/uploads"].max_age == timedelta(hours=25)


def test_the_first_matching_allowed_age_wins():
    rules = Rules(max_age={"beta/*": timedelta(hours=30), "*/uploads": timedelta(hours=25)})

    [backup] = summarize([stored("beta/uploads/1.tar.gz", 1, 10)], rules)

    assert backup.max_age == timedelta(hours=30)


def test_a_mapped_segment_names_its_product():
    [backup] = summarize([stored("a1/orders/1.sql.gz", 1, 10)], Rules(products={"a1": "alpha"}))

    assert backup.product == "alpha"


def test_objects_stored_in_the_same_second_are_ordered_by_name():
    objects = [
        stored("alpha/orders/2026-12-14_0000.sql.gz", 1, 4000),
        stored("alpha/orders/2026-12-14_1200.sql.gz", 1, 4),
    ]

    [backup] = summarize(objects, Rules())

    assert (backup.last_size, backup.previous_size) == (4, 4000)


def test_folders_under_a_group_are_one_backup_named_after_the_shortest_matching_folder():
    objects = [
        stored("alpha/archive/a/2026/12/x.gz", 30, 951_000),
        stored("alpha/archive/a/2027/01/y.gz", 2, 72_000),
        stored("alpha/archive/b/2027/01/z.gz", 3, 10),
        stored("alpha/orders/1.sql.gz", 1, 10),
    ]
    rules = Rules(groups=["alpha/archive/*"], max_age={"alpha/archive/*": timedelta(hours=26)})

    backups = by_folder(summarize(objects, rules))

    assert set(backups) == {"alpha/archive/a", "alpha/archive/b", "alpha/orders"}
    group = backups["alpha/archive/a"]
    assert group.last_modified == NOW - timedelta(hours=2)
    assert group.last_size == 72_000
    assert group.previous_size is None
    assert group.max_age == timedelta(hours=26)
    assert group.product == "alpha"
    assert backups["alpha/orders"].max_age == timedelta(hours=13)


def test_a_group_matching_the_folder_itself_has_no_previous_size():
    objects = [stored("alpha/archive/1.gz", 2, 100), stored("alpha/archive/2.gz", 1, 1)]

    [backup] = summarize(objects, Rules(groups=["alpha/archive"]))

    assert (backup.folder, backup.last_size, backup.previous_size) == ("alpha/archive", 1, None)


def test_an_ignored_folder_under_a_group_stays_ignored():
    objects = [stored("alpha/archive/a/2027/01/y.gz", 1, 1), stored("alpha/archive/old/2020/01/z.gz", 1, 1)]

    backups = summarize(objects, Rules(groups=["alpha/archive/*"], ignore=["alpha/archive/old/*"]))

    assert [backup.folder for backup in backups] == ["alpha/archive/a"]
