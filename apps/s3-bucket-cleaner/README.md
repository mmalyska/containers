# s3-bucket-cleaner

**Deletes objects from an S3 bucket.** One run lists the objects under a prefix, deletes those last modified before a given day, and ends. It never
deletes the newest ones, so a backup job that stopped does not lose its last backups. There is no dry run and no question.

The official `amazon/aws-cli` image plus `jq` and a script.

| Variable | Meaning | Example |
|---|---|---|
| `BUCKET` | The bucket | `backups` |
| `S3_PREFIX` | Only objects whose key starts with this. Must be set; **empty means the whole bucket** | `database/` |
| `OLDER_THAN` | A date as GNU `date -d` reads it. Objects last modified before that day are deleted, those of the day itself are not | `30 days ago` |
| `KEEP_NEWEST` | This many of the newest objects under the prefix always stay, however old they are. Default `24`; `0` turns it off | `7` |

```sh
docker run --rm \
  -e AWS_ACCESS_KEY_ID -e AWS_SECRET_ACCESS_KEY -e AWS_REGION=eu-central-1 \
  -e BUCKET=backups -e S3_PREFIX=database/ -e OLDER_THAN="30 days ago" \
  ghcr.io/mmalyska/s3-bucket-cleaner:rolling
```

- **Prefix:** `KEEP_NEWEST` counts everything under the prefix together. If several backup jobs share it, run the cleaner once per job.
- **Permissions:** `s3:ListBucket` on the bucket and `s3:DeleteObject` on its objects. The credentials come from the usual AWS settings.
- **Other S3 servers:** set `AWS_ENDPOINT_URL_S3`. The server must support `encoding-type=url` when it lists objects.
- **Keys that are written again:** an old object that is replaced between the listing and its deletion is deleted with its new content. Use the
  cleaner for objects that get a new key each time, as backups with a date in their name do.
- **Versioned buckets:** an object gets a delete marker, its older versions stay.
- **Errors:** a missing setting or a listing that fails deletes nothing. If an object cannot be deleted, the run goes on with the others. All of
  these end with an exit code other than 0. The last line of the output says how many objects were found, deleted and failed.
