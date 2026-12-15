use super::*;
use image::{imageops::FilterType, DynamicImage, ImageDecoder, ImageFormat, ImageReader, Limits};
use std::io::Cursor;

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
fn key(owner: Uuid, asset: Uuid, name: &str) -> Key {
    format!("pfps/{owner}/{asset}/{name}.webp").into()
}
const NAMES: [&str; 2] = ["feed", "thumb"];
pub async fn upload(State(a): State<App>, Me(me): Me, mut m: Multipart) -> Result<Json<Value>> {
    let permit = a.slots.clone().acquire_owned().await.map_err(internal)?;
    let (mut file, mut details) = (None, None);
    while let Some(field) = m.next_field().await.map_err(|_| BAD)? {
        match field.name() {
            Some("photo") if file.is_none() => {
                let bytes = field.bytes().await.map_err(|_| BAD)?;
                if bytes.len() > 8 * 1024 * 1024 {
                    return Err(Error(StatusCode::PAYLOAD_TOO_LARGE));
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
    let d = details.ok_or(BAD)?;
    d.validate()?;
    let bytes = file.ok_or(BAD)?;
    let variants = tokio::task::spawn_blocking(move || {
        let _guard = permit;
        process(&bytes, d.offset)
    })
    .await
    .map_err(|_| BAD)?
    .map_err(|_| BAD)?;
    let id = Uuid::new_v4();
    for (name, b) in NAMES.into_iter().zip(variants) {
        a.store
            .put(&key(me, id, name), b.into())
            .await
            .map_err(internal)?;
    }
    publish(&a, me, id, None, d).await
}
pub async fn reuse(
    State(a): State<App>,
    Me(me): Me,
    Path(source): Path<Uuid>,
    Json(d): Json<Details>,
) -> Result<Json<Value>> {
    d.validate()?;
    publish(&a, me, Uuid::new_v4(), Some(source), d).await
}
async fn publish(
    a: &App,
    me: Uuid,
    id: Uuid,
    source: Option<Uuid>,
    d: Details,
) -> Result<Json<Value>> {
    let mut tx = a.db.begin().await?;
    sqlx::query("SELECT id FROM users WHERE id=$1 FOR UPDATE")
        .bind(me)
        .fetch_one(&mut *tx)
        .await?;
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
    sqlx::query("SELECT id FROM users WHERE id=$1 FOR UPDATE")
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
            if let Err(e) = a.store.delete(&key(me, asset, n)).await {
                eprintln!("limpeza {asset}: {e}")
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
