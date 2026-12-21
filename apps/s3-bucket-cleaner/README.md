# s3-bucket-cleaner

**Deletes objects from an S3 bucket.** One run lists the objects under a prefix that were last modified before a given day, deletes each of
them, and ends. There is no dry run and no question.

**It can delete the wrong object,** also one that is newer than that day or outside the prefix, when keys contain certain characters. The date and
the prefix only select what is listed. The script then changes the keys before it deletes:

- `%` followed by two hexadecimal digits is decoded: for an old `database/a%20b` it deletes `database/a b`.
- A line break splits a key in two, and each part is deleted as a key of its own.
- Quotes and backslashes are dropped, or end the run early.
- Spaces and tabs at the start of a key are dropped.

Do not use it on a bucket whose keys can contain any of these.

The official `amazon/aws-cli` image plus `jq` and a script.

| Variable | Meaning | Example |
|---|---|---|
| `BUCKET` | The bucket | `backups` |
| `S3_PREFIX` | Lists only objects whose key starts with this. **Empty: the whole bucket** | `database/` |
| `OLDER_THAN` | A date as GNU `date -d` reads it. Objects last modified before that day are selected, those of the day itself are not (but see the warning above). **Empty: selects everything last modified before today** | `30 days ago` |

```sh
docker run --rm \
  -e AWS_ACCESS_KEY_ID -e AWS_SECRET_ACCESS_KEY -e AWS_DEFAULT_REGION=eu-central-1 \
  -e BUCKET=backups -e S3_PREFIX=database/ -e OLDER_THAN="30 days ago" \
  ghcr.io/mmalyska/s3-bucket-cleaner:rolling
```

`aws s3 ls --recursive s3://backups/database/` shows the keys and dates under a prefix, to check it before the first run. It is no preview: it also
lists objects that are too new, and does not show how the script changes a key.

- **Permissions:** `s3:ListBucket` on the bucket and `s3:DeleteObject` on its objects. The credentials come from the usual AWS settings.
- **Versioned buckets:** an object gets a delete marker, its older versions stay.
- **Errors:** a listing that fails deletes nothing, but the run still ends with 0. Look at its output.
- Tags: `<version>` of the AWS CLI (for example `2.33.4`) and `rolling`.
- Platforms: `linux/amd64`, `linux/arm64`.
