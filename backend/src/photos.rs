use super::*;
use image::{imageops::FilterType, DynamicImage, ImageDecoder, ImageFormat, ImageReader, Limits};
use sha2::{Digest, Sha256};
use std::{io::Cursor, time::Instant};

#[derive(Deserialize)]
pub(super) struct Details {
    #[serde(default)]
    caption: String,
    visibility: String,
    #[serde(default)]
    offset: f64,
}
impl Details {
    fn validate(&self) -> Result<()> {
        if self.caption.chars().count() > 280
            || !matches!(self.visibility.as_str(), "public" | "private" | "friends")
            || !(-1.0..=1.0).contains(&self.offset)
        {
            return Err(BAD);
        }
        Ok(())
    }
}
fn process(bytes: &[u8], offset: f64) -> image::ImageResult<[Vec<u8>; 2]> {
    let mut reader = ImageReader::new(Cursor::new(bytes)).with_guessed_format()?;
    if !matches!(
        reader.format(),
        Some(ImageFormat::Jpeg | ImageFormat::Png | ImageFormat::WebP)
    ) {
        return Err(std::io::Error::other("formato").into());
    }
    let mut limits = Limits::default();
    limits.max_image_width = Some(8192);
    limits.max_image_height = Some(8192);
    limits.max_alloc = Some(128 * 1024 * 1024);
    reader.limits(limits);
    let mut decoder = reader.into_decoder()?;
    let (w, h) = decoder.dimensions();
    if w == 0
        || h == 0
        || u64::from(w) * u64::from(h) > 16_000_000
        || decoder.total_bytes() > 96 * 1024 * 1024
    {
        return Err(std::io::Error::other("dimensões").into());
    }
    let orientation = decoder.orientation()?;
    let mut img = DynamicImage::from_decoder(decoder)?;
    img.apply_orientation(orientation);
    let side = w.min(h);
    let start = |n: u32| ((n - side) as f64 * (1. + offset) / 2.).round() as u32;
    let square = img.crop_imm(start(img.width()), start(img.height()), side, side);
    drop(img);
    // Recria o arquivo somente com pixels RGBA, sem copiar chunks ou perfis.
    let encode = |size| -> image::ImageResult<Vec<u8>> {
        let pixels = square
            .resize_exact(size, size, FilterType::Triangle)
            .into_rgba8();
        let mut buf = Cursor::new(Vec::new());
        DynamicImage::ImageRgba8(pixels).write_to(&mut buf, ImageFormat::WebP)?;
        Ok(buf.into_inner())
    };
    Ok([encode(640)?, encode(256)?])
}
pub fn key(owner: Uuid, asset: Uuid, name: &str) -> Key {
    format!("pfps/{owner}/{asset}/{name}.webp").into()
}
const NAMES: [&str; 2] = ["feed", "thumb"];
// Clients retain a random nonce for one confirmed draft. A different payload
// or owner must never resolve to the same swap, even with a reused nonce.
fn upload_id(owner: Uuid, nonce: Option<&str>, d: &Details, photo: &[u8]) -> Result<Uuid> {
    let Some(n) = nonce else {
        return Ok(Uuid::new_v4());
    };
    if n.len() != 32 || !n.bytes().all(|b| b.is_ascii_hexdigit()) {
        return Err(BAD);
    }
    let mut hash = Sha256::new();
    hash.update(b"pfp-retry-v1");
    hash.update(owner.as_bytes());
    hash.update(n);
    hash.update(d.offset.to_bits().to_be_bytes());
    hash.update((d.visibility.len() as u32).to_be_bytes());
    hash.update(d.visibility.as_bytes());
    hash.update((d.caption.len() as u32).to_be_bytes());
    hash.update(d.caption.as_bytes());
    hash.update(photo);
    let mut bytes = [0; 16];
    bytes.copy_from_slice(&hash.finalize()[..16]);
    bytes[6] = (bytes[6] & 15) | 0x80;
    bytes[8] = (bytes[8] & 63) | 0x80;
    Ok(Uuid::from_bytes(bytes))
}

pub async fn upload(
    State(a): State<App>,
    Me(me): Me,
    headers: axum::http::HeaderMap,
    mut m: Multipart,
) -> Result<impl IntoResponse> {
    a.limits.account(limits::Action::Upload, me)?;
    let started = Instant::now();
    let permit = a.slots.clone().acquire_owned().await.map_err(internal)?;
    let reading = Instant::now();
    let (mut file, mut details) = (None, None);
    while let Some(field) = m.next_field().await.map_err(|_| BAD)? {
        match field.name() {
            Some("photo") if file.is_none() => {
                let bytes = field.bytes().await.map_err(|_| BAD)?;
                if bytes.len() > 8 * 1024 * 1024 {
                    return Err(Error::Http(StatusCode::PAYLOAD_TOO_LARGE));
                }
                file = Some(bytes)
            }
            Some("details") if details.is_none() => {
                details = Some(
                    serde_json::from_slice::<Details>(&field.bytes().await.map_err(|_| BAD)?)
                        .map_err(|_| BAD)?,
                )
            }
            _ => return Err(BAD),
        }
    }
    let processing = Instant::now();
    let d = details.ok_or(BAD)?;
    d.validate()?;
    let bytes = file.ok_or(BAD)?;
    let nonce = headers
        .get("idempotency-key")
        .map(|h| h.to_str().map_err(|_| BAD))
        .transpose()?;
    let id = upload_id(me, nonce, &d, &bytes)?;
    let variants = tokio::task::spawn_blocking(move || {
        let _guard = permit;
        process(&bytes, d.offset)
    })
    .await
    .map_err(|_| BAD)?
    .map_err(|_| BAD)?;
    let saving = Instant::now();
    let result = publish(&a, me, id, None, d, Some(variants)).await?;
    let ms = |duration: std::time::Duration| duration.as_secs_f64() * 1000.;
    let timing = format!(
        "queue;dur={:.2}, receive;dur={:.2}, image;dur={:.2}, save;dur={:.2}",
        ms(reading - started),
        ms(processing - reading),
        ms(saving - processing),
        ms(saving.elapsed())
    );
    Ok(([("server-timing", timing)], result))
}
pub async fn reuse(
    State(a): State<App>,
    Me(me): Me,
    Path(source): Path<Uuid>,
    Json(d): Json<Details>,
) -> Result<Json<Value>> {
    a.limits.account(limits::Action::Upload, me)?;
    d.validate()?;
    publish(&a, me, Uuid::new_v4(), Some(source), d, None).await
}
async fn publish(
    a: &App,
    me: Uuid,
    id: Uuid,
    source: Option<Uuid>,
    d: Details,
    variants: Option<[Vec<u8>; 2]>,
) -> Result<Json<Value>> {
    let mut tx = a.db.begin().await?;
    sqlx::query("SELECT id FROM users WHERE id=$1 AND is_active FOR UPDATE")
        .bind(me)
        .fetch_one(&mut *tx)
        .await?;
    // The owner row lock serializes concurrent retries before writing storage.
    if variants.is_some()
        && id.get_version_num() == 8
        && sqlx::query_scalar::<_, bool>(
            "SELECT EXISTS(SELECT FROM pfp_swaps WHERE owner=$1 AND id=$2)",
        )
        .bind(me)
        .bind(id)
        .fetch_one(&mut *tx)
        .await?
    {
        tx.commit().await?;
        return Ok(Json(json!({"id":id})));
    }
    if let Some(variants) = variants {
        for (name, b) in NAMES.into_iter().zip(variants) {
            a.store
                .put(&key(me, id, name), b.into())
                .await
                .map_err(internal)?;
        }
    }
    let asset: Uuid = if let Some(s) = source {
        sqlx::query_scalar("SELECT asset FROM pfp_swaps WHERE owner=$1 AND id=$2")
            .bind(me)
            .bind(s)
            .fetch_one(&mut *tx)
            .await?
    } else {
        sqlx::query("INSERT INTO pfp_assets(id,owner) VALUES($1,$2)")
            .bind(id)
            .bind(me)
            .execute(&mut *tx)
            .await?;
        id
    };
    sqlx::query("INSERT INTO pfp_swaps(id,owner,asset,caption,visibility,previous) VALUES($1,$2,$3,$4,$5,(SELECT id FROM pfp_swaps WHERE owner=$2 ORDER BY seq DESC LIMIT 1))")
 .bind(id).bind(me).bind(asset).bind(d.caption).bind(d.visibility).execute(&mut *tx).await?;
    tx.commit().await?;
    Ok(Json(json!({"id":id})))
}
pub async fn remove(State(a): State<App>, Me(me): Me, Path(id): Path<Uuid>) -> Result<StatusCode> {
    let mut tx = a.db.begin().await?;
    sqlx::query("SELECT id FROM users WHERE id=$1 AND is_active FOR UPDATE")
        .bind(me)
        .fetch_one(&mut *tx)
        .await?;
    let asset: Uuid =
        sqlx::query_scalar("DELETE FROM pfp_swaps WHERE id=$1 AND owner=$2 RETURNING asset")
            .bind(id)
            .bind(me)
            .fetch_one(&mut *tx)
            .await?;
    let orphan = sqlx::query(
        "DELETE FROM pfp_assets WHERE id=$1 AND NOT EXISTS(SELECT FROM pfp_swaps WHERE asset=$1)",
    )
    .bind(asset)
    .execute(&mut *tx)
    .await?
    .rows_affected()
        == 1;
    tx.commit().await?;
    if orphan {
        for n in NAMES {
            if a.store.delete(&key(me, asset, n)).await.is_err() {
                eprintln!("Falha na limpeza de mídia")
            }
        }
    }
    Ok(StatusCode::NO_CONTENT)
}
pub async fn media(
    State(a): State<App>,
    Me(me): Me,
    Path((id, name)): Path<(Uuid, String)>,
) -> Result<Response> {
    if !NAMES.contains(&name.as_str()) {
        return Err(MISS);
    }
    let (owner, asset): (Uuid, Uuid) = sqlx::query_as(
        "SELECT owner,asset FROM pfp_swaps WHERE id=$1 AND visible_to($2,owner,visibility)",
    )
    .bind(id)
    .bind(me)
    .fetch_one(&a.db)
    .await?;
    let bytes = a
        .store
        .get(&key(owner, asset, &name))
        .await
        .map_err(internal)?
        .bytes()
        .await
        .map_err(internal)?;
    Ok((
        [
            ("content-type", "image/webp"),
            ("cache-control", "private, no-store"),
        ],
        bytes,
    )
        .into_response())
}

#[cfg(test)]
mod tests {
    use super::*;
    #[test]
    fn square_position() {
        let input = image::RgbImage::from_fn(100, 50, |x, _| {
            if x < 50 {
                image::Rgb([255, 0, 0])
            } else {
                image::Rgb([0, 0, 255])
            }
        });
        let mut data = Cursor::new(Vec::new());
        input.write_to(&mut data, ImageFormat::Png).unwrap();
        for (offset, color) in [(-1., [255, 0, 0]), (1., [0, 0, 255])] {
            let variants = process(data.get_ref(), offset).unwrap();
            let thumb = image::load_from_memory(&variants[1]).unwrap().into_rgb8();
            assert_eq!(thumb.get_pixel(128, 128).0, color);
        }
    }
}
