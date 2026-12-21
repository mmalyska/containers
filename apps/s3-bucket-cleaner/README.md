# s3-bucket-cleaner

**Deletes objects from an S3 bucket.** One run lists the objects under a prefix that were last modified before a given day, deletes each of
them, and ends. There is no dry run and no question.

The official `amazon/aws-cli` image plus `jq` and a script.

| Variable | Meaning | Example |
|---|---|---|
| `BUCKET` | The bucket | `backups` |
| `S3_PREFIX` | Only objects whose key starts with this. **Empty: the whole bucket** | `database/` |
| `OLDER_THAN` | A date as GNU `date -d` reads it. Objects last modified before that day are deleted, those of the day itself stay. **Empty: everything last modified before today** | `30 days ago` |

```sh
docker run --rm \
  -e AWS_ACCESS_KEY_ID -e AWS_SECRET_ACCESS_KEY -e AWS_DEFAULT_REGION=eu-central-1 \
  -e BUCKET=backups -e S3_PREFIX=database/ -e OLDER_THAN="30 days ago" \
  ghcr.io/mmalyska/s3-bucket-cleaner:rolling
```

To see what a run would delete, list it first with `aws s3 ls --recursive s3://backups/database/`.

- **Permissions:** `s3:ListBucket` on the bucket and `s3:DeleteObject` on its objects. The credentials come from the usual AWS settings.
- **Versioned buckets:** an object gets a delete marker, its older versions stay.
- **Names:** the script decodes `%XX` in a key, and quotes and backslashes have a meaning for `xargs`. Objects with such characters in their
  name may stay.
- **Errors:** a listing that fails deletes nothing, but the run still ends with 0. Look at its output.
- Tags: `<version>` of the AWS CLI (for example `2.33.4`) and `rolling`.
- Platforms: `linux/amd64`, `linux/arm64`.
