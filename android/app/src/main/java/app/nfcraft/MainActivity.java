package app.nfcraft;

import android.annotation.SuppressLint;
import android.app.Activity;
import android.app.AlertDialog;
import android.content.ActivityNotFoundException;
import android.content.BroadcastReceiver;
import android.content.ClipData;
import android.content.ClipboardManager;
import android.content.Context;
import android.content.Intent;
import android.content.IntentFilter;
import android.content.SharedPreferences;
import android.content.res.ColorStateList;
import android.content.res.Configuration;
import android.graphics.Insets;
import android.graphics.Typeface;
import android.media.AudioManager;
import android.media.ToneGenerator;
import android.net.Uri;
import android.nfc.NfcAdapter;
import android.nfc.Tag;
import android.nfc.tech.NfcA;
import android.os.Build;
import android.os.Bundle;
import android.os.Handler;
import android.os.Looper;
import android.os.SystemClock;
import android.os.VibrationEffect;
import android.os.Vibrator;
import android.print.PrintJob;
import android.print.PrintManager;
import android.provider.Settings;
import android.text.Editable;
import android.text.Html;
import android.text.InputType;
import android.text.SpannableString;
import android.text.Spanned;
import android.text.TextUtils;
import android.text.TextWatcher;
import android.text.style.StyleSpan;
import android.view.View;
import android.view.ViewGroup;
import android.view.WindowInsets;
import android.view.WindowManager;
import android.view.inputmethod.EditorInfo;
import android.view.inputmethod.InputMethodManager;
import android.widget.ArrayAdapter;
import android.widget.CheckedTextView;
import android.widget.EditText;
import android.widget.LinearLayout;
import android.widget.ListView;
import android.widget.PopupMenu;
import android.widget.RadioButton;
import android.widget.ScrollView;
import android.widget.TextView;
import android.widget.Toast;
import android.window.OnBackInvokedCallback;
import android.window.OnBackInvokedDispatcher;

import org.json.JSONArray;
import org.json.JSONException;

import java.util.ArrayList;
import java.util.Collections;
import java.util.Iterator;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;

/**
 * One screen that writes one card at a time.
 *
 * Reader mode is the whole reason this is a native app: while this activity is
 * in the foreground it owns the NFC field, so the system tag viewer never sees
 * a card and cannot steal the scan the way it does from a browser tab.
 *
 * This class shows a {@link CardJob.Result}; it never decides whether a card
 * was written. Every control that could change what a tap does goes through
 * {@link ScanGate}, so a running card always finishes the job it started with.
 */
public final class MainActivity extends Activity implements NfcAdapter.ReaderCallback {

    private static final String PREFS = "card-writer";
    private static final String KEY_URL = "url";
    private static final String KEY_INSPECT = "inspect_only";
    private static final String KEY_ALLOW = "allow_unknown";
    private static final String KEY_RECENT = "recent_urls_v1";

    /**
     * Wooden cards couple weakly and a whole plan (inspect, full read, page
     * writes, full readback, re-inspect) runs while the platform keeps polling
     * the tag. At 250 ms the poll lands in the middle of that and the write
     * tears; the operator sees "card moved" for a card that never left.
     */
    private static final int PRESENCE_CHECK_MS = 2000;
    private static final long PERMIT_MS = 60_000;
    /** A card wobbling on the phone right after success is checked quietly. */
    private static final long SAME_CARD_MS = 3000;

    /**
     * What this process knows about each card it left incomplete or that failed
     * its proof, by UID, and the cards it has proven.
     * They outlive a recreated activity but are never saved: a card's identity
     * and contents stay in memory only.
     */
    private static final Map<String, Ndef.Recovery> RECORDS =
            Collections.synchronizedMap(new LinkedHashMap<>());
    /** The activity on screen, so a card outlived by its activity still reports somewhere. */
    private static MainActivity front;
    private static CardJob.Result undelivered;
    /** Card ID to the link it was proven to hold, in the order the cards were finished. */
    private static final Map<String, String> PROVEN = Collections.synchronizedMap(new LinkedHashMap<>());

    private final Handler ui = new Handler(Looper.getMainLooper());
    private final ScanGate scanGate = new ScanGate();
    private final Runnable expirePermit = this::expirePermit;
    private final BroadcastReceiver adapterChanges = new BroadcastReceiver() {
        @Override public void onReceive(Context context, Intent intent) {
            refreshReader();
        }
    };

    private View root;
    private View stage;
    private Look.Ground ground;
    private StageView stageView;
    private View status;
    private TextView headline;
    private TextView detail;
    private View linkTag;
    private Look.Tag tag;
    private TextView linkLabel;
    private TextView linkShown;
    private EditText url;
    private TextView urlProblem;
    private TextView done;
    private TextView primary;
    private TextView quiet;
    private View linkActions;
    private View readActions;
    private View tally;
    private TextView details;
    private TextView evidence;
    private RadioButton modeWrite;
    private RadioButton modeRead;

    private SharedPreferences prefs;
    private RecentUrls recentUrls;
    private ToneGenerator tones;
    private Vibrator vibrator;
    private boolean destroyed;
    private String pendingSharedUrl;
    private boolean askingShare;
    private boolean printing;

    // The NFC callback is a binder thread and may not read a View. These are
    // what it is allowed to see; they change only while no card is running.
    private volatile String link = "";
    private volatile boolean readOnly;
    private volatile CardJob.Permit permit;
    private volatile long permitUntil;
    private volatile long historyRevision;

    private volatile Scene scene = Scene.NO_LINK;
    private CardJob.Result result;
    private CardJob.Permit offered;
    private int done0;
    private int total0;
    private boolean editing;
    private boolean newLink;
    private boolean showingDetails;
    private Object backCallback;
    private volatile byte[] lastCard;
    private volatile long lastCardAt;

    @Override
    protected void onCreate(Bundle state) {
        super.onCreate(state);
        getWindow().addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON);
        prefs = getSharedPreferences(PREFS, Context.MODE_PRIVATE);
        // Earlier versions had a session-wide overwrite switch. It must not return.
        prefs.edit().remove(KEY_ALLOW).apply();
        vibrator = (Vibrator) getSystemService(Context.VIBRATOR_SERVICE);
        loadRecentUrls();
        link = prefs.getString(KEY_URL, "").trim();
        readOnly = prefs.getBoolean(KEY_INSPECT, false);
        build();
        rest();
        if (state != null && state.containsKey("draft")) {
            beginEdit(state.getString("draft"));
        }
        // An external share is a proposal, never an instruction to write or open a URL.
        if (state != null && state.containsKey("shared_url")) {
            pendingSharedUrl = state.getString("shared_url");
            confirmSharedUrl();
        } else if (state == null) {
            acceptShare(getIntent());
        }
    }

    // ---- Screen ---------------------------------------------------------

    /** Inflates for the current shape of the window and draws what is true now. */
    private void build() {
        setContentView(R.layout.activity_main);
        root = findViewById(R.id.root);
        stage = findViewById(R.id.stage);
        stageView = findViewById(R.id.scene);
        status = findViewById(R.id.status);
        headline = findViewById(R.id.headline);
        detail = findViewById(R.id.detail);
        linkTag = findViewById(R.id.linkTag);
        linkLabel = findViewById(R.id.linkLabel);
        linkShown = findViewById(R.id.linkShown);
        url = findViewById(R.id.url);
        urlProblem = findViewById(R.id.urlProblem);
        done = findViewById(R.id.saveUrl);
        primary = findViewById(R.id.primaryAction);
        quiet = findViewById(R.id.quietAction);
        linkActions = findViewById(R.id.linkActions);
        readActions = findViewById(R.id.readActions);
        tally = findViewById(R.id.tally);
        details = findViewById(R.id.details);
        evidence = findViewById(R.id.evidence);
        modeWrite = findViewById(R.id.modeWrite);
        modeRead = findViewById(R.id.modeRead);

        boolean landscape = findViewById(R.id.stageScroll) != null;
        ground = new Look.Ground(this, !landscape);
        stage.setBackground(ground);
        tag = new Look.Tag(this);
        linkTag.setBackground(tag);
        evidence.setBackground(Look.rounded(this, Look.PAPER, 14));
        for (int id : new int[]{R.id.brandTitle, R.id.headline, R.id.counter, R.id.modeWrite, R.id.modeRead}) {
            ((TextView) findViewById(id)).setTypeface(Look.bold(this));
        }
        for (TextView text : new TextView[]{detail, linkLabel, urlProblem, evidence}) {
            text.setTypeface(Look.body(this));
        }
        url.setTypeface(Look.mono(this));
        url.setBackgroundTintList(ColorStateList.valueOf(0xFF8A7A69));
        // singleLine and wrapping are exclusive in XML; an address should wrap, not hide.
        url.setSingleLine(true);
        url.setHorizontallyScrolling(false);
        url.setMaxLines(6);
        Look.primary(done);
        Look.primary(primary);
        for (int id : new int[]{R.id.quietAction, R.id.pasteUrl, R.id.recentUrls, R.id.openLink,
                R.id.copyLink, R.id.shareLink, R.id.details}) {
            Look.quiet(findViewById(id));
        }
        Look.unbounded(findViewById(R.id.help));
        Look.unbounded(findViewById(R.id.more));
        for (RadioButton half : new RadioButton[]{modeWrite, modeRead}) {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
                half.setCompoundDrawableTintList(getColorStateList(R.color.mode_text));
            }
        }
        adapt(landscape);

        linkTag.setOnClickListener(v -> beginEdit(null));
        done.setOnClickListener(v -> finishEdit());
        url.setOnEditorActionListener((v, action, event) -> {
            if (action != EditorInfo.IME_ACTION_DONE) return false;
            finishEdit();
            return true;
        });
        url.addTextChangedListener(new TextWatcher() {
            public void beforeTextChanged(CharSequence s, int a, int b, int c) { }

            public void onTextChanged(CharSequence s, int a, int b, int c) { }

            public void afterTextChanged(Editable s) {
                if (editing) describeDraft(false);
            }
        });
        findViewById(R.id.pasteUrl).setOnClickListener(v -> paste());
        findViewById(R.id.recentUrls).setOnClickListener(v -> showRecentUrls());
        findViewById(R.id.openLink).setOnClickListener(v -> openHeldLink());
        findViewById(R.id.copyLink).setOnClickListener(v -> copyHeldLink());
        findViewById(R.id.shareLink).setOnClickListener(v -> shareHeldLink());
        findViewById(R.id.help).setOnClickListener(v -> showGuide());
        findViewById(R.id.more).setOnClickListener(this::showMore);
        details.setOnClickListener(v -> {
            showingDetails = !showingDetails;
            evidence.setVisibility(showingDetails ? View.VISIBLE : View.GONE);
        });
        stageView.setOnClickListener(v -> stageView.replay());
        modeWrite.setOnClickListener(v -> chooseMode(false));
        modeRead.setOnClickListener(v -> chooseMode(true));
        root.setOnApplyWindowInsetsListener((v, insets) -> applyInsets(insets));
        root.requestApplyInsets();
    }

    /** Large text gets the room; the drawing gives it up. */
    private void adapt(boolean landscape) {
        Configuration c = getResources().getConfiguration();
        boolean large = c.fontScale > 1.3f;
        ViewGroup.LayoutParams size = stageView.getLayoutParams();
        if (large) size.height = Look.dp(this, landscape ? 84 : 124);
        else if (!landscape) size.height = Look.dp(this, Math.max(160, Math.min(320, c.screenHeightDp * 0.32f)));
        stageView.setLayoutParams(size);
        boolean stacked = large || c.screenWidthDp < 340;
        for (View row : new View[]{linkActions, readActions}) {
            ((LinearLayout) row).setOrientation(stacked ? LinearLayout.VERTICAL : LinearLayout.HORIZONTAL);
        }
        int side = Look.dp(this, c.screenWidthDp < 340 ? 16 : 20);
        // On a wide window the paper stays a readable width; the colour does not stop.
        if (!landscape && c.screenWidthDp > 600) side = Look.dp(this, (c.screenWidthDp - 560) / 2f);
        View panel = findViewById(R.id.panel);
        panel.setPadding(side, panel.getPaddingTop(), side, panel.getPaddingBottom());
        View modes = findViewById(R.id.modeControls);
        ViewGroup.MarginLayoutParams margins = (ViewGroup.MarginLayoutParams) modes.getLayoutParams();
        margins.setMarginStart(side);
        margins.setMarginEnd(side);
        for (RadioButton half : new RadioButton[]{modeWrite, modeRead}) {
            if (large) {
                half.setCompoundDrawablesRelative(null, null, null, null);
                half.setPadding(Look.dp(this, 6), half.getPaddingTop(), Look.dp(this, 6), half.getPaddingBottom());
                half.setGravity(android.view.Gravity.CENTER);
            } else {
                // A start drawable sticks to the edge, so centre the icon and word as one.
                half.getViewTreeObserver().addOnPreDrawListener(() -> {
                    float word = half.getPaint().measureText(half.getText().toString());
                    int start = Math.max(Look.dp(this, 8),
                            Math.round((half.getWidth() - word - Look.dp(this, 32)) / 2));
                    if (start == half.getPaddingStart()) return true;
                    half.setPaddingRelative(start, half.getPaddingTop(), 0, half.getPaddingBottom());
                    return false;
                });
            }
        }
    }

    /**
     * From Android 15 the window is always edge to edge, so the colour runs
     * under the bars and only the content steps back. Before that the system
     * already insets the content and these values are zero.
     */
    private WindowInsets applyInsets(WindowInsets insets) {
        int left, top, right, bottom;
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
            Insets bars = insets.getInsets(WindowInsets.Type.systemBars()
                    | WindowInsets.Type.displayCutout() | WindowInsets.Type.ime());
            left = bars.left; top = bars.top; right = bars.right; bottom = bars.bottom;
        } else {
            left = insets.getSystemWindowInsetLeft();
            top = insets.getSystemWindowInsetTop();
            right = insets.getSystemWindowInsetRight();
            bottom = insets.getSystemWindowInsetBottom();
        }
        boolean landscape = findViewById(R.id.stageScroll) != null;
        if (landscape) {
            root.setPadding(0, 0, right, 0);
            stage.setPadding(left, top, 0, bottom);
            ((View) findViewById(R.id.scroll).getParent()).setPadding(0, top, 0, bottom);
        } else {
            root.setPadding(left, 0, right, bottom);
            stage.setPadding(0, top, 0, stage.getPaddingBottom());
        }
        return insets;
    }

    /** Colour under the clock and buttons, with icons dark enough to read on it. */
    @SuppressWarnings("deprecation")
    private void paintBars(int color) {
        if (Build.VERSION.SDK_INT < 35 && Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
            getWindow().setStatusBarColor(color);
        }
        // The theme already asks for dark icons on API 23 and later.
    }

    @Override public void onConfigurationChanged(Configuration configuration) {
        super.onConfigurationChanged(configuration);
        String draft = editing ? url.getText().toString() : null;
        build();
        if (draft != null) {
            url.setText(draft);
            url.setSelection(url.length());
        }
        render(true);
    }

    /** What to show when no card is being held and no result is waiting to be read. */
    private Scene idle() {
        NfcAdapter adapter = NfcAdapter.getDefaultAdapter(this);
        if (editing) return Scene.EDITING;
        if (adapter == null) return Scene.NO_NFC;
        if (!adapter.isEnabled()) return Scene.NFC_OFF;
        if (permit != null) return Scene.WAIT_SAME;
        if (readOnly) return Scene.READY_READ;
        return Ndef.problem(link) != null ? Scene.NO_LINK : Scene.READY_WRITE;
    }

    /** Leaves any result behind and returns to waiting. */
    private void rest() {
        result = null;
        offered = null;
        showingDetails = false;
        show(idle());
    }

    private void show(Scene next) {
        boolean changed = next != scene;
        scene = next;
        render(changed);
    }

    private void render(boolean changed) {
        ground.setColor(scene.ground);
        paintBars(scene.ground);
        String title = getString(scene.title);
        String message = message();
        headline.setText(title);
        detail.setText(message);
        // Page counts are for the eye. Speaking each one would bury the result.
        if (changed || status.getContentDescription() == null) status.setContentDescription(title + ". " + message);
        String held = result == null ? null : result.held;
        stageView.slip(scene == Scene.READ_LINK ? LinkInput.host(held)
                : scene.lit() || scene == Scene.TOO_LONG ? LinkInput.host(result == null ? link : result.link) : "");
        stageView.face(faceOnStage());
        stageView.show(scene);
        stageView.setVisibility(editing ? View.GONE : View.VISIBLE);
        if (scene == Scene.WRITING || scene == Scene.PARTIAL) stageView.progress(done0, total0);

        boolean reading = scene == Scene.READ_LINK;
        String shown = reading ? held : Ndef.problem(link) == null ? link : "";
        linkLabel.setText(reading ? R.string.link_label_held
                : readOnly ? R.string.link_label_read : R.string.link_label);
        linkShown.setTypeface(shown.isEmpty() ? Look.body(this) : Look.mono(this));
        linkShown.setText(shown.isEmpty() ? getString(R.string.link_empty) : emphasized(shown));
        linkShown.setVisibility(editing ? View.GONE : View.VISIBLE);
        boolean faced = !editing && Ndef.problem(shown) == null;
        tag.setFace(faced ? new FaceArt.Picture(LinkFace.of(shown), Look.dp(this, 44)) : null);
        linkTag.setPaddingRelative(linkTag.getPaddingStart(), linkTag.getPaddingTop(),
                Look.dp(this, faced ? 68 : 16), linkTag.getPaddingBottom());
        linkTag.setClickable(!editing && !reading);
        linkTag.setFocusable(!editing && !reading);
        linkTag.setContentDescription(editing ? null : linkLabel.getText() + ". " + linkShown.getText());
        if (!editing && !reading) {
            linkTag.setAccessibilityDelegate(new View.AccessibilityDelegate() {
                @Override public void onInitializeAccessibilityNodeInfo(View view,
                        android.view.accessibility.AccessibilityNodeInfo info) {
                    super.onInitializeAccessibilityNodeInfo(view, info);
                    info.addAction(new android.view.accessibility.AccessibilityNodeInfo.AccessibilityAction(
                            android.view.accessibility.AccessibilityNodeInfo.ACTION_CLICK,
                            getString(R.string.link_edit_action)));
                }
            });
        } else {
            linkTag.setAccessibilityDelegate(null);
        }
        url.setVisibility(editing ? View.VISIBLE : View.GONE);
        done.setVisibility(editing ? View.VISIBLE : View.GONE);
        if (!editing) urlProblem.setVisibility(View.GONE);

        actions();
        // One decision at a time: changing the link waits until this one is made.
        linkActions.setVisibility(primary.getVisibility() == View.VISIBLE || scene == Scene.WAIT_SAME
                ? View.GONE : View.VISIBLE);
        readActions.setVisibility(reading ? View.VISIBLE : View.GONE);
        findViewById(R.id.modeControls).setVisibility(editing ? View.GONE : View.VISIBLE);
        modeWrite.setChecked(!readOnly);
        modeRead.setChecked(readOnly);

        int count = PROVEN.size();
        tally.setVisibility(count > 0 && !editing && !readOnly ? View.VISIBLE : View.GONE);
        List<LinkFace> faces = new ArrayList<>();
        synchronized (PROVEN) {
            for (String proven : PROVEN.values()) faces.add(LinkFace.of(proven));
        }
        ((LanternString) findViewById(R.id.lanterns)).setFaces(faces);
        ((TextView) findViewById(R.id.counter)).setText(
                getResources().getQuantityString(R.plurals.cards_done, count, count));

        boolean facts = result != null && !editing && !scene.holding();
        details.setVisibility(facts ? View.VISIBLE : View.GONE);
        evidence.setVisibility(facts && showingDetails ? View.VISIBLE : View.GONE);
        if (facts) evidence.setText(facts(result));
        if (changed && !editing) {
            ((ScrollView) findViewById(R.id.scroll)).scrollTo(0, 0);
            ScrollView left = findViewById(R.id.stageScroll);
            if (left != null) left.scrollTo(0, 0);
        }
    }

    /**
     * The card's own face once its link is known, or the face it is about to get.
     * A card that was refused or set aside keeps the plain one.
     */
    private LinkFace faceOnStage() {
        if (scene == Scene.READ_LINK) return LinkFace.of(result.held);
        if (scene.ground == Look.ORANGE || scene.ground == Look.CORAL || readOnly && !scene.lit()) {
            return LinkFace.BRAND;
        }
        String target = result == null ? link : result.link;
        return Ndef.problem(target) == null ? LinkFace.of(target) : LinkFace.BRAND;
    }

    private String message() {
        if (scene == Scene.WRITING && total0 > 0) {
            return getString(R.string.writing_count, Math.min(done0 + 1, total0), total0);
        }
        if (scene == Scene.READ_LINK) return LinkInput.host(result.held);
        if (scene == Scene.WRITTEN && result != null && result.held != null) {
            return getString(R.string.written_over_detail, LinkInput.host(result.held));
        }
        if (scene == Scene.TOO_LONG && result != null && result.card != null && result.needed > 0) {
            return getString(R.string.too_long_sizes, result.needed,
                    result.card.profile.name, result.card.profile.capacity);
        }
        if (scene == Scene.READY_READ && newLink) return getString(R.string.new_link_detail);
        return getString(scene.detail);
    }

    /** At most one filled button, and only when there is a decision to make. */
    private void actions() {
        action(primary, 0, null);
        action(quiet, 0, null);
        switch (scene) {
            case NO_LINK:
                action(primary, R.string.paste_link, this::paste);
                action(quiet, R.string.type_link, () -> beginEdit(null));
                break;
            case NFC_OFF:
                action(primary, R.string.nfc_settings, this::openNfcSettings);
                break;
            case READY_READ:
                if (newLink) action(primary, R.string.switch_to_write, () -> chooseMode(false));
                break;
            case READ_LINK:
                action(primary, R.string.use_this_link, this::useHeldLink);
                break;
            case READ_BLANK:
                action(primary, R.string.switch_to_write, () -> chooseMode(false));
                break;
            case UNFAMILIAR:
            case HIDDEN_DATA:
                if (offered != null) action(primary, R.string.replace_card, this::confirmReplace);
                action(quiet, R.string.leave_card, () -> change(this::rest));
                break;
            case WAIT_SAME:
                action(quiet, android.R.string.cancel, () -> change(() -> {
                    permit = null;
                    rest();
                }));
                break;
            case TOO_LONG:
                action(primary, R.string.link_edit_action, () -> beginEdit(null));
                break;
            case UNSUPPORTED:
                action(quiet, R.string.which_cards, this::showGuide);
                break;
            default:
        }
    }

    private void action(TextView button, int text, Runnable work) {
        button.setVisibility(work == null ? View.GONE : View.VISIBLE);
        if (work == null) {
            button.setOnClickListener(null);
            return;
        }
        button.setText(text);
        button.setOnClickListener(v -> work.run());
    }

    /** The host is the part people recognise, so it carries the weight. */
    private CharSequence emphasized(String value) {
        SpannableString text = new SpannableString(value);
        text.setSpan(new StyleSpan(Typeface.BOLD), 8, 8 + LinkInput.host(value).length(),
                Spanned.SPAN_EXCLUSIVE_EXCLUSIVE);
        return text;
    }

    private String facts(CardJob.Result r) {
        StringBuilder text = new StringBuilder();
        if (r.card != null) {
            fact(text, R.string.fact_chip, getString(R.string.fact_bytes,
                    r.card.profile.name, r.card.profile.capacity));
            fact(text, R.string.fact_id, r.card.uidHex());
        }
        if (r.content != null) {
            String was = r.held != null ? r.held : getString(r.content == CardJob.Content.BLANK
                    ? R.string.content_blank : r.content == CardJob.Content.OUR_INTERRUPTED_WRITE
                    ? R.string.content_ours : R.string.content_unknown);
            fact(text, r.stage != CardJob.Stage.UNTOUCHED ? R.string.fact_before : R.string.fact_holds, was);
        }
        if (r.stage != CardJob.Stage.UNTOUCHED) {
            fact(text, R.string.fact_now, r.verdict.isVerifiedWrite() ? r.link
                    : getString(R.string.content_unconfirmed));
        }
        if (!r.effort.isEmpty()) fact(text, R.string.fact_contact, r.effort);
        if (!r.diagnostic.isEmpty()) fact(text, R.string.fact_note, r.diagnostic);
        return text.toString();
    }

    private void fact(StringBuilder text, int label, String value) {
        if (text.length() > 0) text.append('\n');
        text.append(getString(label)).append(":  ").append(value);
    }

    // ---- Changing what the next card gets --------------------------------

    /** Applies a change only while no card is running, and never half of one. */
    private boolean change(Runnable work) {
        if (!scanGate.beginModal()) {
            toast(R.string.wait_for_card);
            return false;
        }
        try {
            work.run();
        } finally {
            scanGate.endModal();
        }
        refreshReader();
        return true;
    }

    private void chooseMode(boolean read) {
        boolean changed = change(() -> {
            if (readOnly == read) return;
            setReadOnly(read);
            rest();
        });
        if (!changed) {
            modeWrite.setChecked(!readOnly);
            modeRead.setChecked(readOnly);
        }
    }

    private void setReadOnly(boolean read) {
        readOnly = read;
        permit = null;
        newLink = false;
        prefs.edit().putBoolean(KEY_INSPECT, read).apply();
    }

    /**
     * The only way a link becomes the target. Links that arrived from outside
     * the app also move it to Read, so nothing is written by surprise.
     */
    private void setLink(String value, boolean toRead, Runnable after) {
        if (leavesACardUnfinished(value, false)) {
            showModal(new AlertDialog.Builder(this).setTitle(R.string.unfinished_title)
                    .setMessage(R.string.unfinished_body)
                    .setNegativeButton(R.string.keep_link, null)
                    .setPositiveButton(R.string.change_link, (d, which) -> {
                        leavesACardUnfinished(value, true);
                        commitLink(value, toRead, after);
                    }));
            return;
        }
        commitLink(value, toRead, after);
    }

    /** Cards waiting for another link than this one; forgets them when told to. */
    private static boolean leavesACardUnfinished(String value, boolean forget) {
        boolean found = false;
        synchronized (RECORDS) {
            for (Iterator<Ndef.Recovery> all = RECORDS.values().iterator(); all.hasNext(); ) {
                Ndef.Recovery record = all.next();
                // A card that failed its proof is remembered whatever the link is.
                if (record.distrusted() || record.target.equals(value)) continue;
                found = true;
                if (forget) all.remove();
            }
        }
        return found;
    }

    private void commitLink(String value, boolean toRead, Runnable after) {
        change(() -> {
            link = value;
            permit = null;
            prefs.edit().putString(KEY_URL, value).apply();
            rememberDestination(value);
            if (toRead) {
                setReadOnly(true);
                newLink = true;
            }
            rest();
            if (after != null) after.run();
        });
    }

    /** Editing is its own moment: a half-typed link is never a live target. */
    private void beginEdit(String draft) {
        if (editing) return;
        if (!scanGate.beginModal()) {
            toast(R.string.wait_for_card);
            return;
        }
        editing = true;
        permit = null;
        url.setText(draft != null ? draft : link);
        url.setSelection(url.length());
        describeDraft(false);
        refreshReader();
        rest();
        listenForBack(true);
        url.requestFocus();
        url.post(() -> {
            if (editing) keyboard().showSoftInput(url, InputMethodManager.SHOW_IMPLICIT);
        });
    }

    private void finishEdit() {
        String value = LinkInput.tidy(url.getText().toString());
        if (Ndef.problem(value) != null) {
            describeDraft(true);
            url.requestFocus();
            return;
        }
        // The new link, or the question about it, is in place before scanning
        // resumes: a card already on the phone must never get the old one.
        if (!value.equals(link)) setLink(value, false, null);
        else rememberDestination(value);
        endEdit();
    }

    private void endEdit() {
        if (!editing) return;
        editing = false;
        keyboard().hideSoftInputFromWindow(url.getWindowToken(), 0);
        url.clearFocus();
        listenForBack(false);
        scanGate.endModal();
        refreshReader();
        rest();
    }

    /** Says what is right or wrong with the draft. Empty is only wrong on Done. */
    private void describeDraft(boolean insisting) {
        String raw = url.getText().toString().trim();
        String value = LinkInput.tidy(raw);
        Ndef.LinkProblem problem = Ndef.problem(value);
        boolean starting = !insisting && (raw.isEmpty() || "https://".startsWith(raw));
        if (starting) {
            urlProblem.setVisibility(View.GONE);
            return;
        }
        urlProblem.setVisibility(View.VISIBLE);
        urlProblem.setTextColor(problem == null ? Look.FOREST : Look.ERROR);
        urlProblem.setText(problem != null ? explain(problem)
                : Ndef.areaLength(value, new byte[144]) <= 144 ? R.string.link_good : R.string.link_good_large);
    }

    private static int explain(Ndef.LinkProblem problem) {
        switch (problem) {
            case EMPTY: return R.string.problem_empty;
            case NOT_ASCII: return R.string.problem_ascii;
            case TOO_LONG: return R.string.problem_long;
            case BACKSLASH: return R.string.problem_backslash;
            case NOT_HTTPS: return R.string.problem_https;
            case FRAGMENT: return R.string.problem_fragment;
            case LOGIN: return R.string.problem_login;
            case PORT: return R.string.problem_port;
            default: return R.string.problem_host;
        }
    }

    private void paste() {
        if (ScanGate.busy()) {
            toast(R.string.wait_for_card);
            return;
        }
        ClipboardManager clipboard = (ClipboardManager) getSystemService(CLIPBOARD_SERVICE);
        ClipData clip = clipboard.getPrimaryClip();
        CharSequence text = clip == null || clip.getItemCount() == 0 ? null : clip.getItemAt(0).coerceToText(this);
        String raw = text == null ? "" : text.toString().trim();
        if (raw.isEmpty()) {
            toast(R.string.paste_nothing);
            return;
        }
        // Never search a paragraph for a link: what was copied must be the link.
        if (raw.length() > 2048 || TextUtils.indexOf(raw, ' ') >= 0 || TextUtils.indexOf(raw, '\n') >= 0) {
            toast(R.string.paste_extra);
            return;
        }
        String value = LinkInput.tidy(raw);
        if (editing) {
            url.setText(value);
            url.setSelection(url.length());
        } else if (Ndef.problem(value) != null) {
            beginEdit(raw);
        } else {
            setLink(value, false, null);
        }
    }

    private InputMethodManager keyboard() {
        return (InputMethodManager) getSystemService(INPUT_METHOD_SERVICE);
    }

    /** Back leaves the editor with the previous link; otherwise it leaves the app. */
    private void listenForBack(boolean on) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.TIRAMISU) return;
        if (backCallback != null) {
            getOnBackInvokedDispatcher().unregisterOnBackInvokedCallback((OnBackInvokedCallback) backCallback);
            backCallback = null;
        }
        if (on) {
            OnBackInvokedCallback callback = this::endEdit;
            getOnBackInvokedDispatcher().registerOnBackInvokedCallback(
                    OnBackInvokedDispatcher.PRIORITY_DEFAULT, callback);
            backCallback = callback;
        }
    }

    @SuppressLint("GestureBackNavigation")
    @SuppressWarnings("deprecation")
    @Override public void onBackPressed() {
        if (editing) endEdit();
        else super.onBackPressed();
    }

    // ---- The link read from a card ---------------------------------------

    private String heldLink() {
        String held = result == null ? null : result.held;
        return held != null && Ndef.problem(held) == null ? held : null;
    }

    private void useHeldLink() {
        String held = heldLink();
        if (held != null) setLink(held, true, () -> toast(R.string.link_used));
    }

    private void openHeldLink() {
        String held = heldLink();
        if (held == null) return;
        try {
            startActivity(new Intent(Intent.ACTION_VIEW, Uri.parse(held)).addCategory(Intent.CATEGORY_BROWSABLE));
        } catch (ActivityNotFoundException e) {
            toast(R.string.no_browser);
        }
    }

    private void copyHeldLink() {
        String held = heldLink();
        if (held == null) return;
        ((ClipboardManager) getSystemService(CLIPBOARD_SERVICE)).setPrimaryClip(ClipData.newPlainText("link", held));
        // Android 13 and later show their own confirmation.
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.TIRAMISU) toast(R.string.link_copied);
    }

    private void shareHeldLink() {
        String held = heldLink();
        if (held == null) return;
        startActivity(Intent.createChooser(new Intent(Intent.ACTION_SEND).setType("text/plain")
                .putExtra(Intent.EXTRA_TEXT, held), null));
    }

    // ---- Dialogs ----------------------------------------------------------

    /** Close admission before displaying a dialog, not after a Binder callback starts. */
    private AlertDialog showModal(AlertDialog.Builder builder) {
        if (!scanGate.beginModal()) {
            toast(R.string.wait_for_card);
            return null;
        }
        refreshReader();
        AlertDialog dialog = builder.create();
        dialog.setOnDismissListener(d -> {
            scanGate.endModal();
            refreshReader();
        });
        dialog.show();
        return dialog;
    }

    private void confirmReplace() {
        final CardJob.Permit offer = offered;
        if (offer == null) return;
        showModal(new AlertDialog.Builder(this)
                .setTitle(R.string.replace_title).setMessage(R.string.replace_body)
                .setNegativeButton(android.R.string.cancel, null)
                .setPositiveButton(R.string.replace_confirm, (d, which) -> {
                    permitUntil = SystemClock.elapsedRealtime() + PERMIT_MS;
                    permit = offer;
                    ui.removeCallbacks(expirePermit);
                    ui.postDelayed(expirePermit, PERMIT_MS);
                    rest();
                }));
    }

    /** A forgotten permission ends by itself. A running card keeps the job it started with. */
    private void expirePermit() {
        if (permit == null || ScanGate.busy()) return;
        permit = null;
        if (scene == Scene.WAIT_SAME) rest();
    }

    private void showMore(View anchor) {
        PopupMenu menu = new PopupMenu(this, anchor);
        menu.getMenu().add(0, 4, 0, R.string.labels_title);
        menu.getMenu().add(0, 1, 1, R.string.transfer_links);
        menu.getMenu().add(0, 2, 2, R.string.privacy_title);
        menu.getMenu().add(0, 3, 3, R.string.email_support);
        menu.setOnMenuItemClickListener(item -> {
            if (item.getItemId() == 1) showLinkTransfer();
            else if (item.getItemId() == 2) showPrivacy();
            else if (item.getItemId() == 4) showLabels();
            else emailSupport();
            return true;
        });
        menu.show();
    }

    void showPrivacy() {
        showModal(new AlertDialog.Builder(this)
                .setTitle(R.string.privacy_title).setMessage(R.string.privacy_body)
                .setPositiveButton(android.R.string.ok, null));
    }

    private void showGuide() {
        LinearLayout page = new LinearLayout(this);
        page.setOrientation(LinearLayout.VERTICAL);
        int gap = Look.dp(this, 20);
        page.setPadding(gap, Look.dp(this, 12), gap, 0);
        guideStep(page, Scene.NO_LINK, R.string.guide_1_title, R.string.guide_1_body);
        guideStep(page, Scene.CHECKING, R.string.guide_2_title, R.string.guide_2_body);
        guideStep(page, Scene.WRITTEN, R.string.guide_3_title, R.string.guide_3_body);
        page.addView(line(html(getString(R.string.guide_faq)), 15, Look.body(this), 12));
        ScrollView scroll = new ScrollView(this);
        scroll.addView(page);
        showModal(new AlertDialog.Builder(this).setTitle(R.string.help_title).setView(scroll)
                .setNeutralButton(R.string.email_support, (d, which) -> emailSupport())
                .setPositiveButton(android.R.string.ok, null));
    }

    @SuppressWarnings("deprecation")
    private static CharSequence html(String text) {
        return Build.VERSION.SDK_INT >= Build.VERSION_CODES.N
                ? Html.fromHtml(text, Html.FROM_HTML_MODE_COMPACT) : Html.fromHtml(text);
    }

    private void guideStep(LinearLayout page, Scene picture, int title, int body) {
        StageView drawing = new StageView(this);
        drawing.slip("example.com");
        drawing.show(picture);
        drawing.freezeAt(picture == Scene.CHECKING ? 400 : 60_000);
        drawing.setBackground(Look.rounded(this, picture.ground, 16));
        LinearLayout.LayoutParams size = new LinearLayout.LayoutParams(
                LinearLayout.LayoutParams.MATCH_PARENT, Look.dp(this, 138));
        size.topMargin = Look.dp(this, 8);
        page.addView(drawing, size);
        page.addView(line(getString(title), 18, Look.bold(this), 8));
        page.addView(line(getString(body), 15, Look.body(this), 2));
        ((LinearLayout.LayoutParams) page.getChildAt(page.getChildCount() - 1).getLayoutParams()).bottomMargin
                = Look.dp(this, 10);
    }

    private TextView line(CharSequence text, int size, Typeface face, int top) {
        TextView view = new TextView(this);
        view.setText(text);
        view.setTextSize(size);
        view.setTypeface(face);
        view.setTextColor(Look.INK);
        view.setLineSpacing(Look.dp(this, 2), 1);
        LinearLayout.LayoutParams at = new LinearLayout.LayoutParams(
                LinearLayout.LayoutParams.MATCH_PARENT, LinearLayout.LayoutParams.WRAP_CONTENT);
        at.topMargin = Look.dp(this, top);
        view.setLayoutParams(at);
        return view;
    }

    private void emailSupport() {
        // Open the user's mail composer; never attach card evidence, URLs or identifiers.
        Intent mail = new Intent(Intent.ACTION_SENDTO,
                Uri.parse("mailto:" + getString(R.string.support_email)));
        mail.putExtra(Intent.EXTRA_SUBJECT, "nfcraft feedback");
        try {
            startActivity(mail);
        } catch (ActivityNotFoundException e) {
            Toast.makeText(this, getString(R.string.email_unavailable,
                    getString(R.string.support_email)), Toast.LENGTH_LONG).show();
        }
    }

    private void openNfcSettings() {
        try {
            startActivity(new Intent(Settings.ACTION_NFC_SETTINGS));
        } catch (ActivityNotFoundException e) {
            toast(R.string.settings_unavailable);
        }
    }

    private void toast(int text) {
        Toast.makeText(this, text, Toast.LENGTH_LONG).show();
    }

    // ---- Links shared from other apps --------------------------------------

    @Override protected void onNewIntent(Intent intent) {
        super.onNewIntent(intent);
        setIntent(intent);
        acceptShare(intent);
    }

    @Override protected void onSaveInstanceState(Bundle state) {
        super.onSaveInstanceState(state);
        if (pendingSharedUrl != null) state.putString("shared_url", pendingSharedUrl);
        if (editing) state.putString("draft", url.getText().toString());
    }

    private void acceptShare(Intent intent) {
        if (intent == null || !Intent.ACTION_SEND.equals(intent.getAction())
                || !"text/plain".equals(intent.getType())) return;
        CharSequence shared;
        try {
            shared = intent.getCharSequenceExtra(Intent.EXTRA_TEXT);
        } catch (RuntimeException e) {
            shared = null;
        }
        // Never search a paragraph for a link: the whole shared value must be one URL.
        String value = shared == null || shared.length() > 2048 ? "" : shared.toString().trim();
        if (Ndef.validate(value) != null) {
            showModal(new AlertDialog.Builder(this).setTitle(R.string.share_invalid_title)
                    .setMessage(R.string.share_invalid_body)
                    .setPositiveButton(android.R.string.ok, null));
            return;
        }
        if (pendingSharedUrl != null) {
            toast(R.string.share_already_open);
            return;
        }
        pendingSharedUrl = value;
        confirmSharedUrl();
    }

    private void confirmSharedUrl() {
        final String value = pendingSharedUrl;
        if (value == null || askingShare) return;
        if (ScanGate.busy()) {
            // Kept, and asked about as soon as the card is finished.
            toast(R.string.share_waiting);
            return;
        }
        AlertDialog dialog = showModal(new AlertDialog.Builder(this)
                .setTitle(R.string.share_title)
                .setMessage(getString(R.string.share_body, value))
                .setNegativeButton(android.R.string.cancel, null)
                .setPositiveButton(R.string.use_link, (d, which) -> {
                    endEdit();
                    // Imported links begin in Read, even on a warm launch.
                    setLink(value, true, null);
                }));
        askingShare = dialog != null;
        if (dialog != null) dialog.setOnDismissListener(d -> {
            askingShare = false;
            // A recreated activity asks again; only an answer settles it.
            if (!isChangingConfigurations()) pendingSharedUrl = null;
            scanGate.endModal();
            refreshReader();
        });
    }

    // ---- Recent links -------------------------------------------------------

    private void loadRecentUrls() {
        List<String> saved = new ArrayList<>();
        try {
            JSONArray data = new JSONArray(prefs.getString(KEY_RECENT, "[]"));
            for (int i = 0; i < data.length(); i++) {
                Object value = data.opt(i);
                if (value instanceof String) saved.add((String) value);
            }
        } catch (JSONException ignored) {
            // Malformed history cannot change the destination or authorize a write.
        }
        recentUrls = new RecentUrls(saved);
        if (!prefs.contains(KEY_RECENT)) {
            recentUrls.remember(prefs.getString(KEY_URL, ""));
        }
        persistRecentUrls();
    }

    private void persistRecentUrls() {
        prefs.edit().putString(KEY_RECENT, new JSONArray(recentUrls.entries()).toString()).apply();
    }

    private void rememberDestination(String value) {
        if (recentUrls.remember(value)) persistRecentUrls();
    }

    private void showRecentUrls() {
        List<String> entries = recentUrls.entries();
        AlertDialog.Builder dialog = new AlertDialog.Builder(this)
                .setTitle(R.string.recent_title)
                .setPositiveButton(R.string.transfer_links, (d, which) -> showLinkTransfer())
                .setNegativeButton(android.R.string.cancel, null);
        if (entries.isEmpty()) {
            dialog.setMessage(R.string.recent_empty);
        } else {
            dialog.setAdapter(new LinkRows(this, android.R.layout.simple_list_item_1, entries), (d, index) -> {
                String selected = entries.get(index);
                endEdit();
                setLink(selected, false, null);
            });
            dialog.setNeutralButton(R.string.clear_history, (d, which) ->
                    showModal(new AlertDialog.Builder(this)
                            .setTitle(R.string.clear_history_title)
                            .setMessage(R.string.clear_history_message)
                            .setNegativeButton(android.R.string.cancel, null)
                            .setPositiveButton(R.string.clear_history, (confirmation, button) -> {
                                historyRevision++;
                                recentUrls.clear();
                                persistRecentUrls();
                            })));
        }
        showModal(dialog);
    }

    // ---- Labels -----------------------------------------------------------------

    /** Links with their faces. Long links wrap; the end is often what differs. */
    private static final class LinkRows extends ArrayAdapter<String> {
        LinkRows(Context context, int row, List<String> links) {
            super(context, row, links);
        }

        @Override public View getView(int position, View old, ViewGroup parent) {
            TextView row = (TextView) super.getView(position, old, parent);
            row.setTypeface(Look.body(getContext()));
            row.setTextSize(15);
            row.setTextColor(Look.INK);
            row.setMinHeight(Look.dp(getContext(), 60));
            row.setPaddingRelative(Look.dp(getContext(), 24), Look.dp(getContext(), 8),
                    Look.dp(getContext(), 20), Look.dp(getContext(), 8));
            row.setCompoundDrawablePadding(Look.dp(getContext(), 14));
            row.setCompoundDrawablesRelativeWithIntrinsicBounds(
                    new FaceArt.Picture(LinkFace.of(getItem(position)), Look.dp(getContext(), 40)), null,
                    row instanceof CheckedTextView ? row.getCompoundDrawablesRelative()[2] : null, null);
            return row;
        }
    }

    void showLabels() {
        List<String> entries = recentUrls.entries();
        AlertDialog.Builder builder = new AlertDialog.Builder(this).setTitle(R.string.labels_title)
                .setNegativeButton(android.R.string.cancel, null);
        if (entries.isEmpty()) {
            showModal(builder.setMessage(R.string.recent_empty));
            return;
        }
        AlertDialog dialog = showModal(builder
                .setAdapter(new LinkRows(this, android.R.layout.simple_list_item_multiple_choice, entries), null)
                .setPositiveButton(R.string.labels_next, null));
        if (dialog == null) return;
        ListView list = dialog.getListView();
        list.setChoiceMode(ListView.CHOICE_MODE_MULTIPLE);
        for (int i = 0; i < entries.size(); i++) list.setItemChecked(i, true);
        TextView next = dialog.getButton(AlertDialog.BUTTON_POSITIVE);
        list.setOnItemClickListener((parent, row, position, id) -> next.setEnabled(list.getCheckedItemCount() > 0));
        next.setOnClickListener(v -> {
            List<String> chosen = new ArrayList<>();
            for (int i = 0; i < entries.size(); i++) if (list.isItemChecked(i)) chosen.add(entries.get(i));
            // Without a print screen the list stays, and with it the pause in scanning.
            if (print(chosen)) dialog.dismiss();
        });
    }

    /**
     * The list closes before the print screen covers this one. A card resting on
     * the phone must not be written in between, so scanning stays shut until the
     * print screen has come and gone.
     */
    boolean print(List<String> chosen) {
        if (printing || !scanGate.beginModal()) return false;
        printing = true;
        PrintManager printer = (PrintManager) getSystemService(PRINT_SERVICE);
        PrintJob job = null;
        try {
            if (printer != null) job = printer.print("nfcraft labels", new LabelSheet(this, chosen), null);
        } catch (RuntimeException e) {
            job = null;
        }
        if (job != null) return true;
        endPrinting();
        toast(R.string.labels_unavailable);
        return false;
    }

    private void endPrinting() {
        if (!printing) return;
        printing = false;
        scanGate.endModal();
    }

    // ---- Moving links to another phone --------------------------------------------

    private void showLinkTransfer() {
        showModal(new AlertDialog.Builder(this).setTitle(R.string.transfer_links)
                .setMessage(R.string.transfer_body)
                .setNegativeButton(android.R.string.cancel, null)
                .setNeutralButton(R.string.export_links, (d, which) -> {
                    TextView text = new TextView(this);
                    text.setTag("link-transfer-output");
                    text.setText(recentUrls.entries().isEmpty() ? getString(R.string.recent_empty)
                            : LinkTransfer.export(recentUrls.entries()));
                    text.setTextSize(16);
                    text.setTextIsSelectable(true);
                    int side = Look.dp(this, 24);
                    text.setPadding(side, Look.dp(this, 12), side, Look.dp(this, 12));
                    ScrollView scroll = new ScrollView(this);
                    scroll.addView(text);
                    showModal(new AlertDialog.Builder(this).setTitle(R.string.export_links)
                            .setMessage(R.string.export_body).setView(scroll)
                            .setPositiveButton(android.R.string.ok, null));
                })
                .setPositiveButton(R.string.import_links, (d, which) -> showLinkImport()));
    }

    private void showLinkImport() {
        EditText input = new EditText(this);
        input.setTag("link-transfer-input");
        input.setHint(R.string.import_hint);
        input.setInputType(InputType.TYPE_CLASS_TEXT | InputType.TYPE_TEXT_FLAG_MULTI_LINE
                | InputType.TYPE_TEXT_FLAG_NO_SUGGESTIONS);
        input.setMaxLines(6);
        // Keep one extra character so oversized pastes are rejected, never silently accepted.
        input.setFilters(new android.text.InputFilter[]{
                new android.text.InputFilter.LengthFilter(LinkTransfer.MAX_TEXT + 1)});
        android.widget.FrameLayout frame = new android.widget.FrameLayout(this);
        frame.setPadding(Look.dp(this, 20), 0, Look.dp(this, 20), 0);
        frame.addView(input);
        AlertDialog dialog = showModal(new AlertDialog.Builder(this).setTitle(R.string.import_links)
                .setMessage(R.string.import_body).setView(frame)
                .setNegativeButton(android.R.string.cancel, null)
                .setPositiveButton(R.string.preview_links, null));
        if (dialog == null) return;
        dialog.getButton(AlertDialog.BUTTON_POSITIVE).setOnClickListener(v -> {
            final List<String> merged;
            try {
                merged = LinkTransfer.merge(recentUrls.entries(), input.getText().toString());
            } catch (LinkTransfer.Refused e) {
                input.setError(explain(e));
                return;
            }
            AlertDialog preview = showModal(new AlertDialog.Builder(this)
                    .setTitle(R.string.preview_links)
                    .setMessage(getString(R.string.import_preview, merged.size(), LinkTransfer.export(merged)))
                    .setNegativeButton(android.R.string.cancel, null)
                    .setPositiveButton(R.string.import_links, (d, which) -> {
                        historyRevision++;
                        recentUrls = new RecentUrls(merged);
                        persistRecentUrls();
                        setReadOnly(true);
                        if (!editing) rest();
                        toast(R.string.import_complete);
                    }));
            if (preview != null) dialog.dismiss();
        });
    }

    private String explain(LinkTransfer.Refused refused) {
        switch (refused.why) {
            case TOO_MUCH: return getString(R.string.import_too_many);
            case CONTROL: return getString(R.string.import_control);
            case BAD_LINE: return getString(R.string.import_bad_line, refused.line);
            case NOTHING: return getString(R.string.import_nothing);
            default: return getString(R.string.import_full);
        }
    }

    // ---- NFC -------------------------------------------------------------------

    @SuppressLint("UnspecifiedRegisterReceiverFlag")
    @Override
    protected void onResume() {
        super.onResume();
        IntentFilter filter = new IntentFilter(NfcAdapter.ACTION_ADAPTER_STATE_CHANGED);
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            registerReceiver(adapterChanges, filter, Context.RECEIVER_NOT_EXPORTED);
        } else {
            registerReceiver(adapterChanges, filter);
        }
        endPrinting();
        scanGate.resume();
        front = this;
        refreshReader();
        stageView.replay();
        if (undelivered != null) settle(undelivered);
        if (!ScanGate.busy()) confirmSharedUrl();
    }

    private void refreshReader() {
        if (destroyed) return;
        NfcAdapter adapter = NfcAdapter.getDefaultAdapter(this);
        boolean on = adapter != null && adapter.isEnabled();
        if (!scanGate.ready()) {
            if (adapter != null) adapter.disableReaderMode(this);
            return;
        }
        if (on) {
            Bundle extras = new Bundle();
            extras.putInt(NfcAdapter.EXTRA_READER_PRESENCE_CHECK_DELAY, PRESENCE_CHECK_MS);
            adapter.enableReaderMode(this, this,
                    NfcAdapter.FLAG_READER_NFC_A
                            | NfcAdapter.FLAG_READER_SKIP_NDEF_CHECK
                            | NfcAdapter.FLAG_READER_NO_PLATFORM_SOUNDS,
                    extras);
        }
        // A result stays until the next card, unless the phone can no longer scan.
        boolean settled = result != null || scene.holding() || scene == Scene.UNSUPPORTED;
        if (!settled || !on && !ScanGate.busy()) rest();
    }

    @Override
    protected void onPause() {
        scanGate.pause();
        if (front == this) front = null;
        // Permission to replace unfamiliar content never survives leaving the app.
        permit = null;
        ui.removeCallbacks(expirePermit);
        super.onPause();
        unregisterReceiver(adapterChanges);
        NfcAdapter adapter = NfcAdapter.getDefaultAdapter(this);
        if (adapter != null) adapter.disableReaderMode(this);
    }

    @Override
    protected void onDestroy() {
        destroyed = true;
        scanGate.pause();
        super.onDestroy();
        if (tones != null) {
            tones.release();
            tones = null;
        }
    }

    /** Called on a binder thread, never on the UI thread. */
    @Override
    public void onTagDiscovered(Tag tag) {
        // Reader mode can rediscover a tag while the previous pass is still
        // closing. Only one NFC technology may be connected at a time, so this
        // has to be a compare-and-set, not a check followed by a set.
        CardJob.Request request = tag == null ? null : admit(tag.getId());
        if (request == null) {
            return;
        }
        try {
            NfcA nfcA = NfcA.get(tag);
            if (nfcA == null) {
                post(() -> {
                    result = null;
                    offered = null;
                    signal(Scene.UNSUPPORTED);
                    show(Scene.UNSUPPORTED);
                });
                return;
            }
            present(nfcA, request);
        } finally {
            release();
        }
    }

    /** Admits one card and freezes its link, mode and permission in the same step. */
    CardJob.Request admit(byte[] id) {
        CardJob.Request[] job = new CardJob.Request[1];
        boolean admitted = scanGate.beginScan(() -> job[0] = new CardJob.Request(id, link, readOnly,
                SystemClock.elapsedRealtime() < permitUntil ? permit : null, RECORDS.get(Ndef.hex(id))));
        return admitted ? job[0] : null;
    }

    /** Whichever activity is on screen now may have been waiting for this card. */
    void release() {
        scanGate.finishScan();
        ui.post(() -> {
            MainActivity shown = front;
            if (shown == null || ScanGate.busy()) return;
            shown.refreshReader();
            if (shown.scanGate.ready()) shown.confirmSharedUrl();
        });
    }

    void present(NfcA nfcA, CardJob.Request request) {
        final byte[] id = request.uid;
        final long revision = historyRevision;
        final boolean wobble = scene.lit() && java.util.Arrays.equals(id, lastCard)
                && SystemClock.elapsedRealtime() - lastCardAt < SAME_CARD_MS;
        if (!wobble) {
            post(() -> {
                vibrate(new long[]{0, 20});
                done0 = total0 = 0;
                result = null;
                show(Scene.CHECKING);
            });
        }
        CardJob.Result r = CardJob.run(nfcA, request, new CardJob.Listener() {
            @Override public void struggling() {
                if (!wobble) post(() -> show(Scene.WEAK));
            }

            @Override public void progress(int done, int total) {
                post(() -> {
                    done0 = done;
                    total0 = total;
                    show(Scene.WRITING);
                });
            }

            @Override public void checking() {
                post(() -> show(Scene.PROVING));
            }
        });
        // Kept before anything can interrupt this thread or replace the screen.
        String key = Ndef.hex(id);
        if (r.recovery == null) RECORDS.remove(key);
        else RECORDS.put(key, r.recovery);
        // Permission is for one attempt, unless the card left before it was used.
        if (r.verdict != CardJob.Verdict.MOVED) permit = null;
        boolean good = r.verdict.isVerifiedWrite() || r.verdict == CardJob.Verdict.ALREADY;
        boolean confirmed = r.verdict == CardJob.Verdict.ALREADY && request.recovery != null && r.recovery == null;
        // Pages were sent and not proven, so the earlier proof no longer describes this card.
        if (r.stage != CardJob.Stage.UNTOUCHED && !good) PROVEN.remove(key);
        if (r.card != null && (r.verdict.isVerifiedWrite() || confirmed)) PROVEN.put(key, r.link);
        if (good) {
            lastCard = id;
            lastCardAt = SystemClock.elapsedRealtime();
        }
        if (wobble && r.verdict == CardJob.Verdict.ALREADY) return;
        ui.post(() -> {
            MainActivity shown = front != null ? front : destroyed ? null : this;
            if (shown == null) {
                // Between two activities. The next one must not claim a clean start.
                undelivered = r;
                return;
            }
            if (shown == this && r.stage != CardJob.Stage.UNTOUCHED && historyRevision == revision) {
                rememberDestination(r.link);
            }
            shown.settle(r);
        });
    }

    /** Shows how a card ended. */
    private void settle(CardJob.Result r) {
        undelivered = null;
        result = r;
        offered = r.permitOnOffer;
        newLink = false;
        showingDetails = false;
        Scene next = Scene.of(r);
        signal(next);
        show(next);
    }

    private void post(Runnable work) {
        ui.post(() -> {
            if (!destroyed) work.run();
        });
    }

    // ---- Sound and touch ---------------------------------------------------------

    /** The hand is behind the phone, so each kind of ending feels different. */
    private void signal(Scene outcome) {
        int tone;
        long[] pattern;
        if (outcome == Scene.WRITTEN || outcome == Scene.FINISHED) {
            tone = ToneGenerator.TONE_PROP_BEEP;
            pattern = new long[]{0, 60};
        } else if (outcome.lit() || outcome.ground == Look.LILAC && outcome != Scene.MOVED_READING) {
            tone = ToneGenerator.TONE_PROP_ACK;
            pattern = new long[]{0, 40, 60, 40};
        } else if (outcome == Scene.MOVED || outcome == Scene.MOVED_READING) {
            tone = -1;
            pattern = new long[]{0, 30};
        } else if (outcome.ground == Look.PINK || outcome.ground == Look.CORAL) {
            tone = ToneGenerator.TONE_PROP_NACK;
            pattern = new long[]{0, 300, 100, 80, 100, 300};
        } else {
            tone = ToneGenerator.TONE_PROP_NACK;
            pattern = new long[]{0, 120, 100, 120};
        }
        vibrate(pattern);
        if (tone < 0) return;
        if (tones == null) {
            try {
                tones = new ToneGenerator(AudioManager.STREAM_MUSIC, 90);
            } catch (RuntimeException e) {
                return;
            }
        }
        tones.startTone(tone, tone == ToneGenerator.TONE_PROP_NACK ? 400 : 160);
    }

    @SuppressWarnings("deprecation")
    private void vibrate(long[] pattern) {
        if (vibrator == null || !vibrator.hasVibrator()) return;
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            vibrator.vibrate(VibrationEffect.createWaveform(pattern, -1));
        } else {
            vibrator.vibrate(pattern, -1);
        }
    }

    /** Test seam: process-wide card memory must not leak between test cases. */
    static void forgetSession() {
        RECORDS.clear();
        undelivered = null;
        front = null;
        PROVEN.clear();
    }
}
