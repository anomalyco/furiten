use std::sync::atomic::{AtomicUsize, Ordering};

use super::*;

static CHANGES: AtomicUsize = AtomicUsize::new(0);

extern "C" fn changed(ctx: *mut c_void) {
    assert_eq!(ctx as usize, 7);
    CHANGES.fetch_add(1, Ordering::SeqCst);
}

fn request(core: *mut FuritenCore, line: &str) -> String {
    let line = CString::new(line).unwrap();
    unsafe {
        let reply = furiten_request(core, line.as_ptr());
        let text = CStr::from_ptr(reply).to_str().unwrap().to_string();
        furiten_string_free(reply);
        text
    }
}

/// `furiten_card_history`: the history's JSON, or the error's.
fn history(core: *mut FuritenCore, card_id: &str) -> Result<serde_json::Value, serde_json::Value> {
    let card_id = CString::new(card_id).unwrap();
    let mut error = ptr::null_mut();
    let reply = unsafe { furiten_card_history(core, card_id.as_ptr(), &mut error) };
    let ok = !reply.is_null();
    let text = if ok { reply } else { error };
    assert!(!text.is_null(), "neither a history nor an error");
    let json = unsafe { CStr::from_ptr(text) }.to_str().unwrap().to_string();
    unsafe { furiten_string_free(text) };
    let json = serde_json::from_str(&json).unwrap();
    if ok { Ok(json) } else { Err(json) }
}

#[test]
fn a_cards_history_reads_through_the_c_abi() {
    let id = furiten_core::model::ulid();
    let home = std::env::temp_dir().join(format!("rc-ffi-history-{}", &id[16..]));
    let home_c = CString::new(home.to_str().unwrap()).unwrap();
    unsafe {
        let core = furiten_open(home_c.as_ptr(), None, ptr::null_mut(), ptr::null_mut());
        assert!(!core.is_null());
        let next: serde_json::Value =
            serde_json::from_str(&request(core, r#"{"id":1,"method":"review.next"}"#)).unwrap();
        let card = next["result"]["card"]["id"].as_str().unwrap().to_string();
        assert!(history(core, &card).unwrap()["reviews"].as_array().unwrap().is_empty(), "never reviewed");
        request(
            core,
            &format!(
                r#"{{"id":2,"method":"review.answer","params":{{"card_id":"{card}","remembered":true,"duration_ms":1200}}}}"#
            ),
        );
        let read = history(core, &card).unwrap();
        let reviews = read["reviews"].as_array().unwrap();
        assert_eq!(reviews.len(), 1);
        assert_eq!(reviews[0]["remembered"], true);
        assert_eq!(reviews[0]["duration_ms"], 1200);
        assert_eq!(read["card"]["schedule"]["reps"], 1);
        assert_eq!(reviews[0]["schedule"], read["card"]["schedule"]);
        assert_eq!(history(core, "nope").unwrap_err()["code"], "not_found");
        furiten_close(core);
    }
    std::fs::remove_dir_all(home).unwrap();
}

#[test]
fn the_c_abi_passes_protocol_lines_through() {
    let id = furiten_core::model::ulid();
    let home = std::env::temp_dir().join(format!("rc-ffi-{}", &id[16..]));
    let home_c = CString::new(home.to_str().unwrap()).unwrap();
    unsafe {
        let core = furiten_open(home_c.as_ptr(), Some(changed), 7 as *mut c_void, ptr::null_mut());
        assert!(!core.is_null());
        assert!(request(core, r#"{"id":1,"method":"decks.list"}"#).contains("Furiten basics"));
        assert!(request(core, r#"{"id":2,"method":"decks.create","params":{"name":"Spanish"}}"#).contains("Spanish"));
        assert_eq!(CHANGES.load(Ordering::SeqCst), 1);

        let mut error = ptr::null_mut();
        assert!(furiten_open(home_c.as_ptr(), None, ptr::null_mut(), &mut error).is_null());
        assert!(CStr::from_ptr(error).to_str().unwrap().contains("already_running"));
        furiten_string_free(error);
        furiten_close(core);
    }
    std::fs::remove_dir_all(home).unwrap();
}
