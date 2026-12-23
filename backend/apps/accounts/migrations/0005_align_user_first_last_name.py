from django.db import migrations, models


def ensure_name_columns(apps, schema_editor):
    User = apps.get_model("accounts", "User")
    table = User._meta.db_table
    with schema_editor.connection.cursor() as cursor:
        existing = {
            column.name
            for column in schema_editor.connection.introspection.get_table_description(
                cursor, table
            )
        }

    quote = schema_editor.quote_name
    for name in ("first_name", "last_name"):
        if name not in existing:
            schema_editor.execute(
                "ALTER TABLE %s ADD COLUMN %s varchar(80) NOT NULL DEFAULT ''"
                % (quote(table), quote(name))
            )


class Migration(migrations.Migration):
    dependencies = [
        ("accounts", "0004_user_display_name_change_count"),
    ]

    operations = [
        migrations.SeparateDatabaseAndState(
            database_operations=[
                migrations.RunPython(
                    ensure_name_columns,
                    migrations.RunPython.noop,
                ),
            ],
            state_operations=[
                migrations.AddField(
                    model_name="user",
                    name="first_name",
                    field=models.CharField(blank=True, default="", max_length=80),
                ),
                migrations.AddField(
                    model_name="user",
                    name="last_name",
                    field=models.CharField(blank=True, default="", max_length=80),
                ),
            ],
        ),
    ]
