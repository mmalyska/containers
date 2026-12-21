# s3-bucket-cleaner

**Deletes objects from an S3 bucket.** One run lists the objects under a prefix that were last modified before a given day, deletes each of
them, and ends. There is no dry run and no question.

**It can delete an object that is newer than that day.** The script decodes `%XX` in each listed key before it deletes. An old object
`database/a%20b` therefore makes it delete `database/a b`, whatever the age of that one, and the old object stays. Do not use it on a
prefix whose keys contain `%` followed by two hexadecimal digits.

The official `amazon/aws-cli` image plus `jq` and a script.

| Variable | Meaning | Example |
|---|---|---|
| `BUCKET` | The bucket | `backups` |
| `S3_PREFIX` | Only objects whose key starts with this. **Empty: the whole bucket** | `database/` |
| `OLDER_THAN` | A date as GNU `date -d` reads it. Objects last modified before that day are selected, those of the day itself are not (see the warning above for keys with `%XX`). **Empty: selects everything last modified before today** | `30 days ago` |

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
- **Quotes and backslashes** in a key have a meaning for `xargs`, which drops them or stops. Such an object stays, an object with the changed name is
  deleted instead if there is one, and the run may end early.
- **Errors:** a listing that fails deletes nothing, but the run still ends with 0. Look at its output.
- Tags: `<version>` of the AWS CLI (for example `2.33.4`) and `rolling`.
- Platforms: `linux/amd64`, `linux/arm64`.
