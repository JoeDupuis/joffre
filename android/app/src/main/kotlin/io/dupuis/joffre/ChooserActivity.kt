package io.dupuis.joffre

import android.content.Intent
import android.graphics.Color
import android.os.Bundle
import android.view.Gravity
import android.widget.LinearLayout
import android.widget.TextView
import androidx.appcompat.app.AppCompatActivity
import com.google.android.material.button.MaterialButton

class ChooserActivity : AppCompatActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)

        val padding = (24 * resources.displayMetrics.density).toInt()
        val column = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            gravity = Gravity.CENTER
            setPadding(padding, padding, padding, padding)
        }

        column.addView(TextView(this).apply {
            text = "Open Joffre four ways, to compare how the moves between screens feel."
            textSize = 20f
            setTextColor(Color.WHITE)
            setPadding(0, 0, 0, padding)
        })
        column.addView(choice("1. New: one web view that stays") { startActivity(Intent(this, OneViewActivity::class.java)) })
        column.addView(choice("2. Turbo app, our transitions") { turbo(false) })
        column.addView(choice("3. Turbo app, Android's transitions") { turbo(true) })
        column.addView(choice("4. The site in Chrome, as an app") { startActivity(Intent(this, ChromeActivity::class.java)) })
        setContentView(column)
    }

    private fun choice(label: String, open: () -> Unit) = MaterialButton(this).apply {
        text = label
        textSize = 18f
        minHeight = (64 * resources.displayMetrics.density).toInt()
        setBackgroundColor(getColor(R.color.yellow))
        setTextColor(Color.BLACK)
        layoutParams = LinearLayout.LayoutParams(LinearLayout.LayoutParams.MATCH_PARENT, LinearLayout.LayoutParams.WRAP_CONTENT)
        setOnClickListener { open() }
    }

    private fun turbo(nativeMoves: Boolean) {
        startActivity(
            Intent(this, TurboActivity::class.java)
                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TASK)
                .putExtra(TurboActivity.NATIVE_MOVES, nativeMoves)
        )
    }
}
